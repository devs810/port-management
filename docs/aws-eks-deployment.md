# Deploying to AWS EKS

This guide walks through deploying the Port Management System to Amazon EKS.
All manifests live in `k8s/` and are written to work with a standard EKS cluster
(no custom CRDs or operators required).

## Prerequisites

- AWS CLI configured (`aws configure`)
- `eksctl` and `kubectl` installed
- Docker Hub or Amazon ECR account for hosting the service images
- The project built: `.\mvnw.cmd -B -ntp package -DskipTests`

## 1. Create the cluster

```bash
eksctl create cluster \
  --name port-system \
  --region us-east-1 \
  --nodegroup-name workers \
  --node-type t3.medium \
  --nodes 3 \
  --managed
```

Verify access:

```bash
kubectl get nodes
```

## 2. Build and push images

The Dockerfiles are multi-stage (Maven build inside a `maven:3.9-eclipse-temurin-25`
image), so you only need a container registry, not a local JDK/Maven.

### Option A: Amazon ECR

```bash
aws ecr create-repository --repository-name port-system/service-registry --region us-east-1
# ... repeat for api-gateway, vessel-service, berth-service, cargo-service, notification-service

aws ecr get-login-password --region us-east-1 | docker login \
  --username AWS --password-stdin $ACCOUNT_ID.dkr.ecr.us-east-1.amazonaws.com

for svc in service-registry api-gateway vessel-service berth-service cargo-service notification-service; do
  docker build -f $svc/Dockerfile -t $ACCOUNT_ID.dkr.ecr.us-east-1.amazonaws.com/port-system/$svc:latest .
  docker push $ACCOUNT_ID.dkr.ecr.us-east-1.amazonaws.com/port-system/$svc:latest
done
```

### Option B: Docker Hub

```bash
for svc in service-registry api-gateway vessel-service berth-service cargo-service notification-service; do
  docker build -f $svc/Dockerfile -t $DOCKER_USER/port-system-$svc:latest .
  docker push $DOCKER_USER/port-system-$svc:latest
done
```

> Update the `image:` fields in `k8s/services/*.yaml` to your registry path.

## 3. Apply the manifests

```bash
kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/infra/            # postgres, mongodb, kafka
kubectl apply -f k8s/services/         # eureka + the 5 microservices
kubectl apply -f k8s/monitoring/       # prometheus, grafana
```

Wait for everything to be ready:

```bash
kubectl -n port-system rollout status deployment -l app --timeout=300s
kubectl -n port-system get pods
```

## 4. Access the system

```bash
kubectl -n port-system get svc api-gateway prometheus grafana
```

The gateway, Prometheus, and Grafana are exposed as AWS LoadBalancers. Take the
external hostnames from the `EXTERNAL-IP` column.

| Component  | URL                                                      | Credentials        |
|------------|----------------------------------------------------------|--------------------|
| API        | `http://<gateway-lb>:8080/api/port/overview`             | -                  |
| Prometheus | `http://<prometheus-lb>:9090`                            | -                  |
| Grafana    | `http://<grafana-lb>:3000`                               | `admin` / `admin`  |

Seed the system using `scripts/demo.sh` with `BASE_URL=http://<gateway-lb>:8080`.

## 5. Scaling

```bash
kubectl -n port-system scale deployment api-gateway --replicas=3
kubectl -n port-system scale deployment vessel-service --replicas=4
```

Because services register with Eureka and the gateway routes via
`lb://SERVICE-NAME`, scaling out automatically distributes traffic. The CQRS
read model (`cargo-service`) is backed by MongoDB and can be scaled
independently of the write side.

## 6. Production hardening notes

- **Secrets**: move `DB_PASSWORD` / Kafka credentials to AWS Secrets Manager and
  reference via the Secrets Store CSI driver. `DB_PASSWORD: portpass` is a
  demo-only value.
- **Postgres/Mongo durability**: replace `emptyDir` volumes in `k8s/infra` with
  EBS/EFS persistent volumes or use Amazon RDS / DocumentDB managed services.
- **Kafka**: single-node KRaft is fine for a portfolio demo; for production use
  MSK or a multi-broker KRaft cluster (change `replicas` and quorum voters).
- **TLS**: terminate TLS at the LoadBalancer or use an ingress controller
  (e.g. ALB Ingress / NGINX) with ACM certificates.
- **Observability**: point Prometheus at Amazon Managed Prometheus (AMP), or
  scrape to a Grafana Cloud agent; enable HPA based on HTTP metrics for autoscaling.

## 7. Tear down

```bash
eksctl delete cluster --name port-system --region us-east-1
```
