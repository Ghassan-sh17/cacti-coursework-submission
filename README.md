# Cacti Network Monitoring and Administration Enhancements

**Ghassan Al-Shoubi** · Systems and Networks Administration · An-Najah National University

This coursework extends Cacti 1.2.31 with two improvements for system and network administrators: a searchable destination selector when reassigning a graph, and a release comparison view for reviewing changes before an upgrade. The accompanying Ubuntu lab demonstrates both features alongside live monitoring of a Linux host.

[Features](#features) · [Run on Ubuntu](#run-on-ubuntu) · [Demonstration](#demonstration) · [Verification](#verification) · [Repository layout](#repository-layout)

## Features

| Feature | Cacti 1.2.31 baseline | Coursework enhancement |
| --- | --- | --- |
| **Searchable Change Device form** | Graph Management displayed the destination devices in a dropdown. | Filter the choices by fragments of device names or addresses, in any word order. A counter shows the number of matches. The form enables **Continue** after selecting a destination, and the server checks that the submitted device exists. |
| **Compare Releases** | Technical Support displayed the bundled changelog as a full history. | Select a starting and destination release. The comparison displays the changes introduced after the starting release, through the destination release, grouped by version. |

### Searchable Change Device form

The screenshot shows a search for `Nablus`, which narrows 101 available destinations to 20 on the Ubuntu lab.

![Change Device form showing 20 matching devices out of 101 for the Nablus query](docs/screenshots/change-device.png)

### Compare Releases

The screenshot shows a comparison from `1.2.29` to `1.2.31`. The `1.2.31` section appears first, followed by the intervening `1.2.30` section farther down the page.

![Compare Releases showing 1.2.29 and 1.2.31 selected, followed by the 1.2.31 section](docs/screenshots/compare-releases.png)

<details>
<summary>See the intermediate release and the live Linux graph</summary>

![Version 1.2.30 in the same comparison](docs/screenshots/intermediate-release.png)

![Local Linux Machine load-average graph from the Ubuntu demonstration](docs/screenshots/linux-load-average.png)

</details>

## How the lab works

The Cacti poller collects measurements at five-minute intervals. RRDtool stores the time-series samples and renders historical graphs. MariaDB stores Cacti's administrative records, including device definitions and graph associations. The release comparison reads the bundled `CHANGELOG` file and can be used offline.

The lab includes the monitored **Local Linux Machine** and 100 disabled device records for testing the selector. The sample devices are organized across five cities and use documentation-range IP addresses.

## Run on Ubuntu

Use a local Ubuntu machine with `sudo`, internet access for package installation, and PHP 8.1 or later. From the repository root, install the dependencies once and start the lab:

```bash
bash install-deps.sh
bash run-cacti-ubuntu.sh
```

The launcher uses Ubuntu's MariaDB service through a local socket. On first run, it creates a dedicated database and database account, installs Cacti, generates local credentials and seeds the demo devices. Leave the launcher running while using the interface.

Open [Cacti on localhost](http://127.0.0.1:8765/) and sign in as `admin`. Read the generated password in a separate terminal from the repository root:

```bash
cat .lab/admin-password
```

Press **Ctrl+C** in the launcher terminal to stop the web and polling processes. Run `bash run-cacti-ubuntu.sh` again to reopen the same lab. If port 8765 is occupied, use `LAB_WEB_PORT=8767 bash run-cacti-ubuntu.sh`. Startup, web and polling logs are under `.lab/`.

## Demonstration

1. **Live monitoring.** Open **Graphs → Local Linux Machine → Load Average**. The graph needs time to show several samples after a fresh installation.
2. **Destination search.** Go to **Console → Management → Graphs**. Select a graph, choose **Change Device** and click **Go**. Enter `Lab-12` to see five destinations or `12 Nablus` to see one. Enter `no-such-device` to check that **Continue** becomes unavailable. Click **Cancel** after demonstrating the selector to keep the graph assigned to the local machine.
3. **Release comparison.** Go to **Console → Utilities → System Utilities → Technical Support → Compare Releases**. Compare `1.2.29` to `1.2.31`. Scroll from the `1.2.31` section to the `1.2.30` section. Select the same release twice to see the no-changes message.

## Verification

The original coursework build was checked using Playwright and headless Chromium. The screenshots capture the Ubuntu demonstration. See [the verification record](TEST-RESULTS.md) for the test setup and results.

| Check | Observed result |
| --- | --- |
| Search by partial name | `lAb-12` matched 5 destinations |
| Search terms in a different order | `12 Nablus` matched `Nablus-Lab-12-Switch` |
| Empty search results | No destinations matched and **Continue** was disabled |
| Skipped release | `1.2.29` to `1.2.31` displayed 97 changelog entries matching the source |
| Direct upgrade | `1.2.30` to `1.2.31` displayed 91 changelog entries matching the source |
| Equal or reversed releases | The comparison displayed an explanatory message |

To repeat the browser checks, leave the lab running and execute these commands in a second terminal from the repository root with Python's `venv` module installed:

```bash
python3 -m venv .venv
.venv/bin/pip install playwright
.venv/bin/python -m playwright install chromium
.venv/bin/python tests/browser.py
```

If the lab uses a different web port, pass the same `LAB_WEB_PORT` to the test command.

## Repository layout

| Path | Contents |
| --- | --- |
| [`coursework.patch`](coursework.patch) | The application changes against the Cacti 1.2.31 baseline |
| [`cacti/graphs.php`](cacti/graphs.php) and [`cacti/include/layout.js`](cacti/include/layout.js) | Destination selector, search behaviour and server-side destination check |
| [`cacti/utilities.php`](cacti/utilities.php) and [`cacti/lib/release_compare.php`](cacti/lib/release_compare.php) | Compare Releases tab and changelog range logic |
| [`run-cacti-ubuntu.sh`](run-cacti-ubuntu.sh) | Launcher for the Ubuntu MariaDB service |
| [`tests/browser.py`](tests/browser.py) and [`TEST-RESULTS.md`](TEST-RESULTS.md) | Browser checks and verification notes |
| [`docs/screenshots/`](docs/screenshots/) | Screenshots of the Ubuntu demonstration |

## Upstream attribution

This coursework builds on [Cacti 1.2.31](https://github.com/Cacti/cacti/releases/tag/release%2F1.2.31) by The Cacti Group. The baseline commit is `1e8eaca26b84b128c39ce8cc8ece42d7ff76aac1`. See the [bundled Cacti license](cacti/LICENSE) and [upstream documentation](https://github.com/Cacti/documentation).
