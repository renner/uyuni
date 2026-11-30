---
name: Unscheduled SUSE Multi-Linux Manager 5.1 MU
about: Use this template for Unscheduled SUSE Multi-Linux Manager 5.1 MU
title: 'Unscheduled 5.1.Z.P Maintenance Update submission'
labels: ["vega-squad", "5.1"]
projects: ["SUSE/35"]
assignees: ''

---
# Reasons of the unscheduled MU

# Important changes, for the release notes

-

## patchinfos

- Server:
- Proxy:
- RBS:

# Deadlines

- Check the [Release Calendar](https://confluence.suse.com/display/SUSEMANAGER/Release+calendar)
- Submission: DD.MM.YYYY
- Release: DD.MM.YYYY
- Jira: https://jira.suse.com/browse/MSQA-XXXXX

# Additional notes

- [ ] Does this Maintenance Update include a refresh of the VM and bare metal images? If so, please provide a link to the related issue.
- [ ] Does this Maintenance Update include updates for the monitoring stack? If so, please provide the related info at least in the section `Important changes, for the release notes`.
- [ ] Does this Maintenance Update require changes to the maintenance channels? If so
  - [ ] Mention them in the Jira ticket for Maintenance
  - [ ] Check if the fake channels in [Devel:Galaxy:Manager:Channels](https://build.suse.de/project/show/Devel:Galaxy:Manager:Channels) need changes too
  - [ ] Check if any product definition in [000product_SP7](https://build.suse.de/package/show/Devel:Galaxy:Manager:5.1/000product_SP7) or [000productcompose](https://build.suse.de/package/show/Devel:Galaxy:Manager:5.1/000productcompose) or [000package-groups](https://build.suse.de/package/show/Devel:Galaxy:Manager:5.1/000package-groups) or [000release-packages](https://build.suse.de/package/show/Devel:Galaxy:Manager:5.1/000release-packages). If so, don't forget to check and prepare a PR for https://src.suse.de/products/SUSE_Multi-Linux_Manager/src/branch/5.1/

# Procedure

https://confluence.suse.com/display/SUSEMANAGER/Maintenance+Update+procedure

# Needed issues or EPICs to be included in this version

Add any additional bugzilla report, PR, or EPIC that must be included in this release.

You can also create sub-issues if preferred, but the needed information must be mentioned in this section for having an overview of still pending changes that could block the release.

-

# TODO some days before

Add more tasks if needed.

- [ ] Check that there are no pending PRs to be included in the given maintenance update
  - [ ] spacewalk: https://github.com/SUSE/spacewalk/pulls?q=is%3Apr+is%3Aopen+-is%3Adraft
  - [ ] uyuni-tools: https://github.com/SUSE/uyuni-tools/pulls?q=is%3Apr+is%3Aopen+-is%3Adraft
  - [ ] check with Abid if there are PRs that he wants to include
- [ ] Create the JIRA ticket, with placeholders for the IDs (this is needed by ION squad too)
  - [ ] Don't forget to specify the due date
  - [ ] Add to the ticket all the info that will help the Maintenance team working at the maintenance requests, such as changes to the channels, packages that should not be added because they are only build dependencies...
- [ ] Prepare the version bumps for the new MU
  - [ ] Increase `web.version` in `web/conf/rhn_web.conf` (`x.y.z.p+1`) in `Manager-5.1-MU-5.1.Z.P` branch using the script [update_rhn_web_conf.py](https://gitlab.suse.de/galaxy/suma-release-tools/-/blob/master/update_rhn_web_conf.py?ref_type=heads)
  - [ ] Check that the sed that replaces the default tag for SUSE Multi-Linux Manager in the `push.sh` script in the corresponding **MU branch** of [uyuni-tools](https://github.com/SUSE/uyuni-tools) specifies the same version you added in `web.version`. If the value is outdated, update it with a PR for [uyuni-tools](https://github.com/SUSE/uyuni-tools) against the corresponding **MU branch**. For example, see the [PR done](https://github.com/SUSE/uyuni-tools/pull/43) for fixing the default pull tag after the release of SUSE Manager 5.0.2.
  - [ ] Push changes to `Manager-5.1-MU-5.1.Z.P` branch
- [ ] Verify if there is any important pending PR/SR on the following:
  - [ ] `git-obs api "/repos/Galaxy/MLMTools/pulls?state=open" | jq '.[] | select(.base.ref == "devel-stable") | {number, title, url: .html_url, author: .user.login}'`
  - [ ] https://build.suse.de/project/show/Devel:Galaxy:Manager:5.1 or via `osc -A https://api.suse.de rq list -t submit -s new,review --incoming Devel:Galaxy:Manager:5.1`
- [ ] IF documentation update is needed:
  - [ ] ask the Doc Squad to submit an update of the doc package to `Devel:Galaxy:Manager:5.1` project
  - [ ] ask the Doc Squad to open a Merge Request for the [documentation.suse.com repository](https://gitlab.suse.de/susedoc/docserv-external-tree-suma), this should be ready before the release, and NOT merged
  - [ ] Confirm that the SR for the documentation is merged
- [ ] Quick review changelogs with `tito-wrapper`, and request changes if needed
- [ ] Tag the needed sources with `tito tag`. Do **NOT** tag if the version has not been already bumped in `web/conf/rhn_web.conf` (`web.version`), as requested in one of the previous points.
- [ ] Run the jobs [manager-5.1-releng-2obs](https://ci.suse.de/view/Manager/view/Manager-5.1/job/manager-5.1-releng-2obs/) and [manager-5.1-uyunitools-2obs](https://ci.suse.de/view/Manager/view/Manager-5.1/job/manager-5.1-uyunitools-2obs/) with **parameters** and select the branch `Manager-5.1-MU-5.1.Z.P` as source.
  - [ ] Check that they have packaged and submitted the changes from `Manager-5.1-MU-5.1.Z.P` branch into the relevant https://build.suse.de/project/subprojects/Devel:Galaxy:Manager:5.1 project.
- [ ] Extensions based on **SLE 15-SP7**: prepare the submissions with `patch-creator`. For any new packages that will be added to the codestreams, fetch the groups what will maintain them (one per package) and document this at the release card.
- [ ] Extensions based on **SL Micro 6.1**: use the script [`submit-mlm-product.sh`](https://gitlab.suse.de/galaxy/suma-release-tools/-/blob/master/submit-mlm-product.sh?ref_type=heads). Remember to run the script with the `-b --batch-all` option and to specify the incident ID if maintenance already gave you one. If you don't have the incident ID you can already create the PR, but you will have to re-run the script with `-r --resubmit`option to also update the aggregates. If you miss some of the data remember to mark the PR as draft (add `WIP:` at the beginning of the PR title).
  - [ ] Ask maintenance to provide the ID of the Maintenance Incident where they merged the maintenance request with the containers. You will need the ID for the `-i, --incident` parameter of the script
  - [ ] Ask maintenance to provide the patchinfo. This will be added later on as a follow-up commit on the existing pull request. Remember to re-run the script with `-r --resubmit` option too.
  - [ ] When the PR is ready, remove the `WIP:`from the PR title.
- [ ] Add all the IDs (and notes, if any), to the JIRA ticket, and ping the Maintenance Team at [#discuss-susemamanager-maintenance](https://app.slack.com/client/T02863RC2AC/C02DEF2U0E5)
- [ ] Add links to the patchinfos on top of this issue, and send for the PO with a link to this issue, and the deadline for the SR for the release notes.
- [ ] Submit the release notes (if any). In case of (re)submissions for the release notes, ask maintenance to let the containers rebuild with the release notes and afterward ask to let the Micro 6.1 based extensions rebuild.
- [ ] Create the GitHub issues for the submission and release of the next MU.
