# Verification record

Tested on 27 November 2026 using a separate Linux workspace with Debian 13, PHP 8.4.27, MariaDB 11.8.9, RRDtool and headless Chromium. The Ubuntu package-install command still needs to run on the target laptop if dependencies are missing.

## Baseline and implementation

| Check | Observed result |
|---|---|
| Unmodified Cacti 1.2.31 in Chromium | Change Device displayed 101 choices (100 test records and Local Linux Machine). No destination search field in that form. The existing ChangeLog displayed releases without range selectors. |
| Install and sign in | Cacti's CLI installer completed, the local Linux template created four graphs, and an authenticated session reached Graph Management. |
| Test fixtures | SQL counted 100 disabled coursework hosts and zero poller items assigned to those hosts. Running the seed twice did not duplicate the records. |
| Local monitoring | The built-in poller ran against the local Linux device. The first recorded cycle processed five RRD files. |
| Substring search | Mixed-case input `lAb-12` narrowed the 101 destinations to five. `12 Nablus` narrowed them to one. A valid selected ID survived further filtering while it still matched. |
| Empty result and clear | Unmatched input removed every destination and disabled Continue. Clearing the query restored the original option order and required an explicit destination. |
| Confirmation | In a disposable database, Chromium clicked Continue to move the Load Average graph. Graph Management showed the new title. A SQL join confirmed graph 2 belonged to Nablus-Lab-12-Switch. The other three remained with Local Linux Machine. |
| Skipped release | For 1.2.29 → 1.2.31, all 97 displayed entries matched the release blocks in CHANGELOG individually and in order. |
| Direct upgrade | For 1.2.30 → 1.2.31, all 91 entries matched. |
| Equal, reversed, unknown | Each produced an explanatory message with no result entries. |
| Restart | The lab launcher reopened the same database and retained credentials and fixtures. The browser suite passed again. |
| Patch | The source diff passed `git apply --check` against the stock release. |

These are functional results. No human task-completion times were measured. The later Ubuntu demonstration confirmed setup, login, live Linux readings and both feature screens. The automated assertions were recorded in the Debian and Chromium test environment.

## Repeat the checks

Use the signed-in browser suite described in README.md. It selects a destination and checks whether Continue can actually be clicked, without committing a graph move. To repeat the live move for a demonstration, use one local graph, confirm its new device and switch it back afterwards. The included copy is clean and has no test passwords or runtime database.

## Upstream scope

The two upstream feature requests are broader than this course submission. Issue #3590 has historical cross-references to #3611 and #5533. The stable Utilities page already includes a changelog. The inspected development branch also contains a Highlights/Full changelog page and a contiguous-substring select-menu search. The independently implemented contribution here is a token-based destination selector on the stable Change Device form and an explicit two-version range over the bundled changelog. This archive is a local academic project and no upstream submission was made.
