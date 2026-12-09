.PHONY: venv test lint fmt build up down logs \
        tf-init plan apply destroy outputs push deploy k shell grafana loadtest

PREFIX  := ci-andrei-pryakhin-4047
REGION  := us-east-1
TAG     ?= $(shell git rev-parse HEAD)
TF      := terraform -chdir=infra

venv:
	uv venv --python 3.12 .venv && VIRTUAL_ENV=.venv uv pip install -r requirements-dev.txt

test:
	.venv/bin/pytest -q

lint:
	.venv/bin/ruff check . && .venv/bin/ruff format --check .

fmt:
	.venv/bin/ruff format . && .venv/bin/ruff check --fix . && terraform fmt -recursive infra

build:
	docker build -t campus-app:dev .

up:
	docker compose up --build -d

down:
	docker compose down

logs:
	docker compose logs -f app

tf-init:
	$(TF) init

plan:
	$(TF) plan -out=tfplan

apply:
	$(TF) apply tfplan

destroy:
	$(TF) destroy

outputs:
	$(TF) output

push:
	$(eval REGISTRY := $(shell aws sts get-caller-identity --query Account --output text).dkr.ecr.$(REGION).amazonaws.com)
	aws ecr get-login-password --region $(REGION) | docker login --username AWS --password-stdin $(REGISTRY)
	docker build --platform linux/arm64 -t $(REGISTRY)/$(PREFIX)-app:$(TAG) .
	docker push $(REGISTRY)/$(PREFIX)-app:$(TAG)

deploy:
	scripts/deploy.sh $(TAG)

k:
	scripts/k.sh $(ARGS)

shell:
	scripts/session.sh $(or $(HOST),k3s-server)

grafana:
	scripts/session.sh grafana

loadtest:
	k6 run -e BASE_URL=$(shell $(TF) output -raw app_url) -e RATE=$(or $(RATE),60) -e DURATION=$(or $(DURATION),15m) loadtest/steady.js
