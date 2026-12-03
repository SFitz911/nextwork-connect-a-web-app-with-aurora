#!/usr/bin/env bash
# Real-AWS check: make the EC2 instance an Apache + PHP web server, point the team directory (web/html/index.php)
# at the Aurora writer endpoint, add two people through the form and read the page back.
# NOTE: docs/aws-real-run.txt is the run of 2 Dec 2026, which used my earlier page (SamplePage.php). This script was
# updated on 3 Dec for the rewritten page and has not been run on AWS since.
# Requests are made on the instance itself (curl localhost) so no web port is opened to the internet.
set -u
source "$(dirname "$0")/eic.sh"
EP=$(jq -r .writer_endpoint.value $TF_OUTPUTS)
I=$(aws ec2 describe-instances --filters Name=tag:Name,Values=nextwork-aurora-client Name=instance-state-name,Values=running --query 'Reservations[0].Instances[0].InstanceId' --output text)
aws rds describe-db-clusters --db-cluster-identifier nextwork-aurora --query 'DBClusters[0].[Engine,EngineVersion,Status]' --output text
wait_ssh $I || exit 1
echo "--- install Apache + PHP + mysqli on the instance"
eic_ssh $I "sudo dnf install -y -q httpd php php-pdo php-mysqlnd >/dev/null 2>&1; sudo systemctl enable --now httpd >/dev/null 2>&1; httpd -v | head -1; php -v | head -1"
echo "--- deploy index.php and dbinfo.inc (DB_SERVER = Aurora writer endpoint; password sent over SSH stdin, not printed)"
_push $I
tar -C web -cf - html inc | ssh "${SSHO[@]}" ec2-user@$(_pubip $I) "sudo tar -C /var/www -xf -"
_push $I
printf '%s\n' "$TF_VAR_db_password" | ssh "${SSHO[@]}" ec2-user@$(_pubip $I) "read -r PW; sudo tee /var/www/inc/dbinfo.inc >/dev/null <<PHP
<?php
define('DB_SERVER', '$EP');
define('DB_USERNAME', 'admin');
define('DB_PASSWORD', '\$PW');
define('DB_DATABASE', 'sample');
?>
PHP
sudo chmod 640 /var/www/inc/dbinfo.inc; sudo chgrp apache /var/www/inc/dbinfo.inc; echo dbinfo.inc written"
echo "--- add two people (one name is an injection attempt) and read the page back"
eic_ssh $I "curl -s -o /dev/null -w 'POST -> HTTP %{http_code}\n' -X POST localhost/ --data-urlencode 'full_name=Grace Hopper' --data-urlencode 'city=Arlington';
 curl -s -o /dev/null -w 'POST -> HTTP %{http_code}\n' -X POST localhost/ --data-urlencode \"full_name=x'); DROP TABLE people; --\" --data-urlencode 'city=Nowhere';
 curl -s localhost/ | grep -oE '<h1>[^<]*</h1>|<td>[^<]*</td><td>[^<]*</td><td>[^<]*</td>|<p>[0-9]+ people.</p>'"
