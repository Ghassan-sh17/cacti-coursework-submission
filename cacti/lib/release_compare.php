<?php
/* SPDX-License-Identifier: GPL-2.0-or-later */

function cacti_release_sections($path) {
	$sections = array();
	$version = null;
	foreach (file($path, FILE_IGNORE_NEW_LINES) ?: array() as $line) {
		$line = trim($line);
		if (preg_match('/^\d+(?:\.\d+)+[a-z]?$/D', $line)) {
			$version = $line;
			$sections[$version] = array();
		} elseif ($version !== null && $line !== '' && !str_starts_with($line, 'Copyright (c)') && trim($line, '-') !== '') {
			$sections[$version][] = $line;
		}
	}
	return $sections;
}

function cacti_render_release_compare($path) {
	$sections = cacti_release_sections($path);
	$versions = array_keys($sections); // Official file is ordered newest first, including historical letter suffixes.
	if (!$versions) {
		print '<tr><td>' . __esc('Release history unavailable.') . '</td></tr>';
		return;
	}
	$from = get_nfilter_request_var('from_version', $versions[1] ?? $versions[0]);
	$to = get_nfilter_request_var('to_version', $versions[0]);
	print '<tr><td><form method="get" action="utilities.php">';
	print '<input type="hidden" name="action" value="view_tech"><input type="hidden" name="tab" value="compare">';
	foreach (array('from_version' => array(__('From version'), $from), 'to_version' => array(__('To version'), $to)) as $field => $control) {
		print '<label for="' . $field . '">' . html_escape($control[0]) . '</label> ';
		print '<select name="' . $field . '" id="' . $field . '">';
		foreach ($versions as $version) {
			print '<option value="' . html_escape($version) . '"' . ($version === $control[1] ? ' selected' : '') . '>' . html_escape($version) . '</option>';
		}
		print '</select> ';
	}
	print '<button type="submit" class="ui-button ui-corner-all ui-widget">' . __esc('Compare') . '</button></form></td></tr>';
	$start = array_search($from, $versions, true);
	$end = array_search($to, $versions, true);
	if ($start === false || $end === false || $start <= $end) {
		if ($start === false || $end === false) {
			$message = __('Choose two listed versions.');
		} elseif ($start === $end) {
			$message = __('No releases between these versions.');
		} else {
			$message = __('Choose a destination version at least as recent as the starting version.');
		}
		print '<tr><td role="status">' . html_escape($message) . '</td></tr>';
		return;
	}
	foreach (array_slice($versions, $end, $start - $end) as $version) {
		html_section_header(__('Version %s', $version), 1);
		foreach ($sections[$version] as $line) {
			form_alternate_row();
			print '<td class="release-entry" data-release="' . html_escape($version) . '">' . html_escape($line) . '</td>';
			form_end_row();
		}
	}
}
