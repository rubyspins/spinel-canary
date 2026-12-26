#!/usr/bin/env bash
set -euo pipefail
case "$PROJECT" in
  spin-campfire)
    sudo apt-get update
    sudo apt-get install -y libvips-dev ffmpeg poppler-utils libsqlite3-dev ;;
  spin-jobs)
    sudo service postgresql start
    sudo -u postgres psql -v ON_ERROR_STOP=1 -c "CREATE USER spinjobs WITH PASSWORD 'spinjobs'"
    sudo -u postgres createdb -O spinjobs spinjobs_check ;;
  spin-cast)
    sudo service postgresql start
    sudo -u postgres psql -v ON_ERROR_STOP=1 -c "ALTER USER postgres WITH PASSWORD 'postgres'"
    sudo -u postgres createdb spin_cast_test ;;
  spinoff)
    sudo service postgresql start
    sudo -u postgres psql -v ON_ERROR_STOP=1 -c "CREATE USER spinoff WITH PASSWORD 'spinoff'"
    sudo -u postgres createdb -O spinoff spinoff_test ;;
  spin-storage)
    arch=amd64
    if [[ $(uname -m) == aarch64 ]]; then arch=arm64; fi
    name=rclone-v1.76.0-linux-$arch
    curl -fsSLO "https://downloads.rclone.org/v1.76.0/$name.zip"
    curl -fsSL https://downloads.rclone.org/v1.76.0/SHA256SUMS | grep " $name.zip$" | sha256sum --check
    unzip -q "$name.zip"
    sudo install "$name/rclone" /usr/local/bin/rclone ;;
esac
sudo ln -sf "$(command -v clang)" /usr/local/bin/cc
