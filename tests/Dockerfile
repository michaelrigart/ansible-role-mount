ARG BASE
FROM ${BASE}
RUN apt-get update -qq \
  && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
    ca-certificates mount python3-venv sudo systemd systemd-sysv
COPY requirements.txt /tmp/requirements.txt
RUN python3 -m venv /opt/ansible \
  && /opt/ansible/bin/pip install --quiet --requirement /tmp/requirements.txt
ENV PATH=/opt/ansible/bin:$PATH
CMD ["/sbin/init"]
