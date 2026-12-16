#!/usr/bin/env bash
# Builds PetClinic with jitLLM on the GPU as a GraalVM native image: Spring Boot, Spring AI, jitLLM,
# the TornadoVM runtime, its Metal driver and TC (TornadoVM's kernel compiler) in one executable.
# The GPU kernels are still compiled when the app runs, as on the JVM.
#
#   native/build-jitllm-native.sh          -> target/native/petclinic-jitllm
#
# Steps:
#   1. Spring AOT (the jitllm and native Maven profiles), with the jitllm Spring profile active.
#   2. Tracing: the AOT-processed app runs on the GraalVM JVM with the native-image agent, answers
#      questions (chat and embedding kernels on the GPU), and shuts down, writing the reflection,
#      resource and FFM metadata it used.
#   3. native-image, with that metadata and Spring's AOT metadata.
# TornadoVM comes from Maven Central with the app (no SDK); its drivers reach the GPU through FFM.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${GRAALVM_HOME:=$HOME/.sdkman/candidates/java/25.2.4-graalce}"
export JAVA_HOME=$GRAALVM_HOME PATH=$GRAALVM_HOME/bin:$PATH
out=target/native; mkdir -p "$out"

# 1. Spring AOT
./mvnw -B -q -Pjitllm,native,'!openai' -DskipTests -Dspring-boot.aot.jvmArguments=-Dspring.profiles.active=jitllm spring-javaformat:apply package
rm -rf "$out/app" && mkdir -p "$out/app" && (cd "$out/app" && jar xf ../../spring-petclinic-ai-4.0.0-SNAPSHOT.jar)
# target/classes holds the AOT-generated classes and META-INF resources; the libraries come from the jar
cp="target/classes:$(ls "$out"/app/BOOT-INF/lib/*.jar | tr '\n' ':')"

jvm=(--enable-native-access=ALL-UNNAMED
     --add-modules jdk.unsupported,java.management,jdk.management,jdk.incubator.vector
     --add-opens java.base/java.lang=ALL-UNNAMED)
# run-time settings, passed to the tracing JVM and, later, to the executable
run=(-Duse.tornadovm=true -Dtornado.device.memory=16GB)
main=org.springframework.samples.petclinic.PetClinicApplication
# found by native-image on the class path, next to the metadata of Spring AOT and GraalVM's repository
config=target/classes/META-INF/native-image/petclinic/jitllm-trace

# 2. Tracing
if [[ ${TRACE:-1} == 1 ]]; then
  rm -rf "$config"
  log=$out/trace.log
  # record only what jitLLM and TornadoVM do: Spring AOT and GraalVM's metadata cover the rest
  java -agentlib:native-image-agent=config-output-dir="$config",caller-filter-file=native/trace-filter.json "${jvm[@]}" "${run[@]}" \
       -Dspring.aot.enabled=true \
       -cp "$cp" "$main" --spring.profiles.active=jitllm > "$log" 2>&1 &
  pid=$!
  until grep -qE "ector store loaded|APPLICATION FAILED|Application run failed" "$log" || ! kill -0 $pid 2>/dev/null; do sleep 1; done
  grep -q "ector store loaded" "$log" || { echo "the tracing run failed: $log"; kill $pid 2>/dev/null; exit 1; }
  for q in "Please list the owners that come to the clinic." "How many veterinary cardiologists are there?" \
           "Add a dog for Betty Davis, owner id 2. Its name is Moopsie." \
           "Add a new owner: John Smith, 12 Oak St., Madison, phone 6085550000."; do
    curl -s -X POST -H 'Content-Type: text/plain' -H 'X-Conversation-Id: trace' --data "$q" localhost:8080/chat; echo
  done
  curl -s localhost:8080/ >/dev/null; curl -s localhost:8080/owners?lastName= >/dev/null; curl -s localhost:8080/vets.html >/dev/null
  kill -TERM $pid; wait $pid || true
  python3 native/filter-trace.py "$config/reachability-metadata.json"
fi

# 3. native-image, through the native Maven plugin (it adds GraalVM's reachability metadata for
#    Hibernate and the other libraries); the jitllm profile adds FFM support and the traced metadata
./mvnw -B -q -Pjitllm,native,'!openai' -DskipTests -Dspring-boot.aot.jvmArguments=-Dspring.profiles.active=jitllm native:compile
cp target/petclinic-jitllm "$out/petclinic-jitllm"
echo "built $out/petclinic-jitllm; run it from the repository root with NATIVE=1 ./run-jitllm.sh"
