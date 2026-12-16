#!/usr/bin/env bash
# Runs PetClinic with its chat model on the GPU, in this JVM, through jitLLM and TornadoVM.
#   ./mvnw -Pjitllm,'!openai' -DskipTests package   (once)
#   ./run-jitllm.sh [Spring arguments]               JAVA_OPTS for extra JVM options
#   NATIVE=1 ./run-jitllm.sh                          the native image instead of the JVM
#   THINKING=1 ./run-jitllm.sh                        Qwen 3 reasons before it answers
set -euo pipefail
cd "$(dirname "$0")"
: "${JAVA_HOME:=$HOME/.sdkman/candidates/java/25.0.2-tem}"
export PATH=$JAVA_HOME/bin:$PATH
thinking=()
if [[ ${THINKING:-0} == 1 ]]; then
  # the reasoning counts toward max-tokens
  thinking=(--spring.ai.jitllm.chat.thinking=enabled --spring.ai.jitllm.chat.max-tokens=4096)
fi
if [[ ${NATIVE:-0} == 1 ]]; then  # the GraalVM native image from native/build-jitllm-native.sh
    exec target/native/petclinic-jitllm -Duse.tornadovm=true -Dtornado.device.memory="${TORNADO_DEVICE_MEMORY:-16GB}" \
        --spring.profiles.active=jitllm ${thinking[@]+"${thinking[@]}"} "$@"
fi
# TornadoVM comes from Maven Central with the app (no SDK): its drivers reach the GPU through FFM
exec java --enable-native-access=ALL-UNNAMED \
    --add-modules jdk.incubator.vector \
    -Duse.tornadovm=true \
    -Dtornado.device.memory="${TORNADO_DEVICE_MEMORY:-16GB}" \
    ${JAVA_OPTS:-} -jar "${PETCLINIC_JAR:-target/spring-petclinic-ai-4.0.0-SNAPSHOT.jar}" \
    --spring.profiles.active=jitllm ${thinking[@]+"${thinking[@]}"} "$@"
