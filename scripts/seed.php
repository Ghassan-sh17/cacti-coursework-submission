<?php
// Run in the private lab only, after the Cacti installer.
if (PHP_SAPI !== 'cli') { exit(1); }
chdir(__DIR__ . '/../cacti');
require_once 'include/cli_check.php';
if ($database_default !== 'cacti' || CACTI_VERSION !== '1.2.31') {
	throw new RuntimeException('Unexpected lab database or Cacti version.');
}
$pdo = $database_sessions["$database_hostname:$database_port:$database_default"];
$pdo->beginTransaction();
try {
	$find = $pdo->prepare('SELECT id FROM host WHERE external_id = ?');
	$add = $pdo->prepare("INSERT INTO host (description, hostname, external_id, disabled, snmp_version, availability_method) VALUES (?, ?, ?, 'on', 0, 0)");
	foreach (array('Nablus', 'Jenin', 'Hebron', 'Ramallah', 'Tulkarm') as $campus => $city) {
		for ($lab = 1; $lab <= 20; $lab++) {
			$n = $campus * 20 + $lab;
			$key = 'coursework-device-' . $n;
			$find->execute(array($key));
			if (!$find->fetchColumn()) {
				$add->execute(array(sprintf('%s-Lab-%02d-Switch', $city, $lab), "192.0.2.$n", $key));
			}
		}
	}
	if (!db_fetch_cell("SELECT COUNT(*) FROM graph_local")) {
		throw new RuntimeException('Local Linux graph template was not installed.');
	}
	$pdo->commit();
} catch (Throwable $e) {
	$pdo->rollBack();
	throw $e;
}
echo "Device fixtures ready.\n";
