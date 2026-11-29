FROM debian:trixie

RUN apt-get update && \
	apt-get install -y \
	apache2 perl python3 python-is-python3 php php-mbstring\
	libapache2-mod-php libapache2-mod-fcgid libfcgi-perl \
	libdbi-perl libdbd-sqlite3-perl

# mod_cgi を有効化
RUN a2enmod cgid fcgid

COPY apache/000-default.conf /etc/apache2/sites-available/000-default.conf

EXPOSE 80

CMD ["apachectl", "-D", "FOREGROUND"]
