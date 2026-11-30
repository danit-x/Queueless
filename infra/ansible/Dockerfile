# Small, pinned Ansible runner. Jenkins builds it on the lab agent and runs
# the playbook inside it, so Ansible never has to be installed on the lab PC
# (no sudo there) or on Windows.
FROM python:3.12-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends openssh-client \
 && rm -rf /var/lib/apt/lists/*

RUN pip install --no-cache-dir "ansible-core~=2.18.0"

WORKDIR /work/infra/ansible
ENTRYPOINT ["ansible-playbook"]
