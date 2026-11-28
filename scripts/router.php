<?php
// Local development server. Permit UI entry points and public assets only.
$path = rawurldecode(parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH));
$root = realpath(__DIR__ . '/../cacti');
$file = realpath($root . $path);
if ($path === '/') { return false; }
if ($file !== false && str_starts_with($file, $root . DIRECTORY_SEPARATOR)) {
	$relative = substr($file, strlen($root) + 1);
	if (preg_match('~^[a-z0-9_]+\.php$~D', $relative)
		|| preg_match('~^(images|include|locales)/.+\.(js|css|png|gif|svg|jpg|jpeg|ico|woff2?|ttf|eot|json|mo)$~iD', $relative)) {
		return false;
	}
}
http_response_code(404);
echo 'Not found';
