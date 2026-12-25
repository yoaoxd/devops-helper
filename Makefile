.PHONY: test dashboards terraform-test render
TF_ROOT := terraform/examples/platform
test:
	python3 -m unittest discover -s tests -v

dashboards:
	python3 grafana/build.py

terraform-test:
	terraform fmt -check -recursive terraform
	terraform -chdir=$(TF_ROOT) init -input=false -backend=false
	terraform -chdir=$(TF_ROOT) validate
	terraform -chdir=$(TF_ROOT) test

render:
	kubectl kustomize gitops/app
