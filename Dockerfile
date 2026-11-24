FROM ghcr.io/netivism/docker-debian-base:trixie
MAINTAINER Jimmy Huang <jimmy@netivism.com.tw>

ENV \
  COMPOSER_HOME=/root/.composer \
  PATH=/root/.composer/vendor/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# basic packages install
RUN \
    apt-get update && \
    apt-get install -y rsyslog apt-transport-https wget gnupg gcc make autoconf libc-dev pkg-config qpdf curl vim git-core supervisor procps

# add PHP sury
WORKDIR /etc/apt/sources.list.d
RUN curl -sSL https://packages.sury.org/php/README.txt | bash

#mariadb
RUN \
    apt-get install -y wget mariadb-server mariadb-backup mariadb-client libjemalloc2

# wkhtmltopdf
WORKDIR /tmp
RUN \
  apt-get install -y fonts-droid-fallback fontconfig && \
  wget -nv https://github.com/wkhtmltopdf/packaging/releases/download/0.12.6.1-3/wkhtmltox_0.12.6.1-3.bookworm_amd64.deb -O wkhtmltox.deb && \
  apt-get update && \
  apt-get install -y ./wkhtmltox.deb && \
  rm -f wkhtmltox.deb

# pdf fonts: default Liberation Sans + Droid Sans Fallback, plus Noto CJK
RUN \
  apt-get update && \
  apt-get install -y --no-install-recommends fonts-liberation fonts-droid-fallback fonts-noto-cjk
COPY container/fontconfig/09-pdf-default-fonts.conf /etc/fonts/conf.d/09-pdf-default-fonts.conf
RUN \
  fc-cache -f && \
  fc-match Helvetica | grep -q "Liberation Sans" && \
  fc-list -q "Droid Sans Fallback" && \
  fc-list -q "Noto Sans CJK TC"

# php
WORKDIR /
RUN \
  apt-get update && \
  apt-get install -y \
    php8.3 \
    php8.3-curl \
    php8.3-imap \
    php8.3-gd \
    php8.3-mysql \
    php8.3-mbstring \
    php8.3-xml \
    php8.3-memcached \
    php8.3-cli \
    php8.3-fpm \
    php8.3-zip \
    php8.3-bz2 \
    php8.3-ssh2 \
    php8.3-yaml

RUN \
  curl -sS https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer && \
  cd /root/.composer && \
  find . | grep .git | xargs rm -rf && \
  composer clearcache

### PHP FPM Config
# remove default enabled site
COPY container/php /home/docker/php
RUN \
  mkdir -p /var/www/html/log/supervisor && \
  cp -f /home/docker/php/default83.ini /etc/php/8.3/docker_setup.ini && \
  ln -s /etc/php/8.3/docker_setup.ini /etc/php/8.3/fpm/conf.d/ && \
  cp -f /home/docker/php/default83_cli.ini /etc/php/8.3/cli/conf.d/ && \
  cp -f /home/docker/php/default_opcache_blacklist /etc/php/opcache_blacklist && \
  sed -i 's/^listen = .*/listen = 80/g' /etc/php/8.3/fpm/pool.d/www.conf && \
  sed -i 's/^pm = .*/pm = ondemand/g' /etc/php/8.3/fpm/pool.d/www.conf && \
  sed -i 's/;daemonize = .*/daemonize = no/g' /etc/php/8.3/fpm/php-fpm.conf && \
  sed -i 's/^pm\.max_children = .*/pm.max_children = 8/g' /etc/php/8.3/fpm/pool.d/www.conf && \
  sed -i 's/^;pm\.process_idle_timeout = .*/pm.process_idle_timeout = 15s/g' /etc/php/8.3/fpm/pool.d/www.conf && \
  sed -i 's/^;pm\.max_requests = .*/pm.max_requests = 50/g' /etc/php/8.3/fpm/pool.d/www.conf && \
  sed -i 's/^;request_terminate_timeout = .*/request_terminate_timeout = 7200/g' /etc/php/8.3/fpm/pool.d/www.conf


COPY container/mysql/mysql-init.sh /usr/local/bin/mysql-init.sh
COPY container/rsyslogd/rsyslog.conf /etc/rsyslog.conf
COPY container/supervisord/supervisord.conf /etc/supervisor/conf.d/supervisord.conf
RUN \
  mkdir -p /run/php && chmod 777 /run/php

RUN \
  echo 'source $VIMRUNTIME/defaults.vim' > /etc/vim/vimrc.local && \
  echo "let skip_defaults_vim = 1" >> /etc/vim/vimrc.local && \
  echo "if has('mouse')" >> /etc/vim/vimrc.local && \
  echo "  set mouse=" >> /etc/vim/vimrc.local && \
  echo "endif" >> /etc/vim/vimrc.local

### develop tools
ENV \
  PATH=$PATH:/root/phpunit \
  PHANTOMJS_VERSION=1.9.8

#xdebug
RUN \
  apt-get update && \
  apt-get install -y php-pear gcc make autoconf libc-dev pkg-config php8.3-dev libmcrypt-dev php8.3-cgi net-tools
RUN \
  mkdir -p /var/www/html/log/xdebug && chown -R www-data:www-data /var/www/html/log/xdebug && \
  pecl install xdebug && \
  bash -c "echo zend_extension=xdebug.so > /etc/php/8.3/mods-available/xdebug.ini" && \
  bash -c "phpenmod xdebug" && \
  cp -f /home/docker/php/develop.ini /etc/php/8.3/fpm/conf.d/x-develop.ini

#phpunit
RUN \
  mkdir -p /root/phpunit/extensions && \
  wget -O /root/phpunit/phpunit https://phar.phpunit.de/phpunit-10.phar && \
  chmod +x /root/phpunit/phpunit && \
  cp /home/docker/php/phpunit.xml /root/phpunit/ && \
  echo "alias phpunit='phpunit -c ~/phpunit/phpunit.xml'" > /root/.bashrc

RUN \
  apt-get remove -y php8.3-dev gcc make autoconf libc-dev pkg-config php-pear && \
  apt-get autoremove -y && \
  apt-get clean && rm -rf /var/lib/apt/lists/*

# npm / nodejs
RUN \
  sed -i 's/Components:.*$/Components: main contrib non-free/g' /etc/apt/sources.list.d/debian.sources && apt-get update && \
  cd /tmp && \
  mkdir -p /tmp/playwright && cd /tmp/playwright && \
  curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.7/install.sh | bash && \
  \. "$HOME/.nvm/nvm.sh" && \
  nvm install 24 && \
  node -v && npm -v && \
  npm install -g -D @playwright/test && \
  npx playwright install --with-deps chromium

### END
WORKDIR /var/www/html
ENV TERM=xterm
CMD ["/usr/bin/supervisord"]
