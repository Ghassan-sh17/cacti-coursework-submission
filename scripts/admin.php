<?php
if (PHP_SAPI !== 'cli') { exit(1); }
chdir(__DIR__ . '/../cacti');
require_once 'include/cli_check.php';
$password = trim(stream_get_contents(STDIN));
if (strlen($password) < 16) { exit(1); }
$set = $database_sessions["$database_hostname:$database_port:$database_default"]->prepare("UPDATE user_auth SET password = ?, must_change_password = '' WHERE id = 1 AND username = 'admin'");
$set->execute(array(password_hash($password, PASSWORD_DEFAULT)));
