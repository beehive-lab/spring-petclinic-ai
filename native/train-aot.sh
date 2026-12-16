#!/usr/bin/env bash
# Trains a JDK 25 AOT cache (Project Leyden) for a PetClinic jar: extracts it (the JDK caches classes
# from plain jars, not from jars nested in a Spring Boot jar), runs it once until the Spring context
# is refreshed, and writes target/aot-<backend>/app.aot.
#   native/train-aot.sh [jitllm]      JAR=... to train another jar than target/'s
# Then: PETCLINIC_JAR=target/aot-<backend>/petclinic-<backend>.jar JAVA_OPTS=-XX:AOTCache=target/aot-<backend>/app.aot ./run-<backend>.sh
set -euo pipefail
cd "$(dirname "$0")/.."
b=${1:-jitllm}
: "${JAVA_HOME:=$HOME/.sdkman/candidates/java/25.0.2-tem}"
export PATH=$JAVA_HOME/bin:$PATH
dir=target/aot-$b
rm -rf "$dir"
jar=${JAR:-$(ls target/spring-petclinic-ai-*-SNAPSHOT.jar)}
java -Djarmode=tools -jar "$jar" extract --destination "$dir"
[[ $(basename "$jar") == petclinic-$b.jar ]] || mv "$dir/$(basename "$jar")" "$dir/petclinic-$b.jar"
PETCLINIC_JAR=$dir/petclinic-$b.jar JAVA_OPTS="-XX:AOTCacheOutput=$dir/app.aot -Dspring.context.exit=onRefresh" ./run-$b.sh
ls -la "$dir/app.aot"
