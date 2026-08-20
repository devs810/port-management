# syntax=docker/dockerfile:1
FROM maven:3.9-eclipse-temurin-25 AS build
WORKDIR /workspace
COPY pom.xml .
COPY common common
COPY service-registry service-registry
COPY vessel-service vessel-service
COPY berth-service berth-service
COPY cargo-service cargo-service
COPY notification-service notification-service
COPY api-gateway api-gateway
RUN mvn -B -q -pl notification-service -am package -DskipTests

FROM eclipse-temurin:25-jre
WORKDIR /app
COPY --from=build /workspace/notification-service/target/*.jar app.jar
EXPOSE 8084
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75.0", "-jar", "app.jar"]
