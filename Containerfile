ARG RUBY_VERSION=4.0
FROM docker.io/library/ruby:${RUBY_VERSION}
RUN apt-get update && apt-get install -y --no-install-recommends clang sudo postgresql libpq-dev libsqlite3-dev libssl-dev unzip \
 && useradd -m runner && echo 'runner ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/runner
ENV IN_CANARY=1 LANG=C.UTF-8
WORKDIR /home/runner
COPY *.rb matrix.yml setup.sh ./
COPY .github/workflows/ .github/workflows/
USER runner
ENTRYPOINT ["ruby","local.rb"]
