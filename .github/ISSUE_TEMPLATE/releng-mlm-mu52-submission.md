---
name: SUSE Multi-Linux Manager 5.2 MU submission
about: Use this template for SUSE Multi-Linux Manager 5.2 MU submissions
title: 'X.Y.Z Maintenance Update submission'
labels: ["vega-squad", "5.2"]
projects: ["SUSE/35"]
assignees: ''

---

# Important changes, for the release notes

-

# Deadlines

Check the [Release Calendar](https://confluence.suse.com/display/SUSEMANAGER/Release+calendar)

- Freeze:
- Submission:
- Release:
- Jira tracker:

# Procedure

https://confluence.suse.com/display/SUSEMANAGER/Maintenance+Update+procedure

# Needed issues or EPICs to be included in this version

Add any additional bugzilla report, PR, or EPIC that must be included in this release.

You can also create sub-issues if preferred, but the needed information must be mentioned in this section for having an overview of still pending changes that could block the release.

-

# TODO some days before

Add more tasks if needed.

- [ ] Review the content of the channel files. Reminder: the new SLFO extensions are managed by the Git workflow.
- [ ] Review pending PRs:
  - [ ] 15-SP7 based product: `git-obs api "/repos/Galaxy/SUSE_Multi-Linux_Manager/pulls?state=open" | jq '.[] | select(.base.ref == "devel_sle15-5.2") | {number, title, url: .html_url, author: .user.login}'`
  - [ ] Micro 6.2 based product: `git-obs api "/repos/Galaxy/SUSE_Multi-Linux_Manager/pulls?state=open" | jq '.[] | select(.base.ref == "devel_sle16-5.2") | {number, title, url: .html_url, author: .user.login}'`
  - [ ] Packages consumed by the products: `git-obs api "/repos/Galaxy/SUSE_Multi-Linux_Manager-packages/pulls?state=open" | jq '.[] | select(.base.ref == "devel_mlm-5.2") | {number, title, url: .html_url, author: .user.login}'`
  - [ ] Client tools products (look generically at the open PRs since we use one branch per client tool): `git-obs api "/repos/Galaxy/MLMTools-products/pulls?state=open" | jq '.[]  | {number, title, url: .html_url, author: .user.login}'`
  - [ ] Client tools packages: `git-obs api "/repos/Galaxy/MLMTools/pulls?state=open" | jq '.[] | select(.base.ref == "devel-stable") | {number, title, url: .html_url, author: .user.login}'`
- [ ] Lock the branches
  - [ ] [Edit the branch protection rule](https://github.com/SUSE/spacewalk/settings/branch_protection_rules/80278870) for the `Manager-5.2` branch  on `SUSE/spacewalk`.
    - [ ] Ensure that the checkbox `Restrict who can push to matching branches` is marked
    - [ ] Rename the `Branch name pattern` from `BRANCH-TO-BE-LOCKED-FOR-MU-52` to `Manager-5.2` and save the rule
  - [ ] [Edit the branch protection rule](https://github.com/SUSE/uyuni-tools/settings/branch_protection_rules/80278928) for the branch `Manager-5.2` on `SUSE/uyuni-tools`.
    - [ ] Ensure that the checkbox `Restrict who can push to matching branches` is marked
    - [ ] Rename the `Branch name pattern` from `BRANCH-TO-BE-LOCKED-FOR-MU-52` to `Manager-5.2` and save the rule
- [ ] Send an email to galaxy-devel@suse.de informing that the branches `SUSE/spacewalk:Manager-5.2` and `SUSE/uyuni-tools:Manager-5.2` are locked, and adjust the topic on the slack channel [#team-multi-linux-manager](https://suse.slack.com/archives/C02D78LLS04)
- [ ] Ask the Doc Squad to submit a Pull Request for the package [`susemanager-docs_en` on branch `devel-mlm-5.2`](https://src.suse.de/Galaxy/susemanager-docs_en/src/branch/devel_mlm-5.2/), and ask them to warn the translators so they can start their work. A Merge Request for the [documentation.suse.com repository](https://gitlab.suse.de/susedoc/docserv-external-tree-suma) should get created a few days before the release
- [ ] After the branch freeze, ask [Orion](https://suse.slack.com/archives/C02DDMY6R0R) to prepare the PR for the code translations. If nobody from Orion is available, ask @parlt91. They will add us as reviewers.
- [ ] Increase `web.version` in `web/conf/rhn_web.conf` (`x.y.z+1`) in `spacewalk/Manager-5.2` branch (use the script `update_rhn_web_conf.py`)
  - [ ] Check that the sed that replaces the default tag for SUSE Multi-Linux Manager in the [push.sh](https://github.com/SUSE/uyuni-tools/blob/Manager-5.2/push.sh) script in [uyuni-tools](https://github.com/SUSE/uyuni-tools) specifies the same version you added in `web.version`. If the value is outdated, update it with a PR for [uyuni-tools](https://github.com/SUSE/uyuni-tools). For example, see the [PR done](https://github.com/SUSE/uyuni-tools/pull/271) for bumping the default pull tag for Multi-Linux Manager 5.2.1
- [ ] Quick review changelogs with `tito-wrapper` in both `SUSE/spacewalk:Manager-5.2` and `SUSE/uyuni-tools:Manager-5.2` , and request changes if needed. In case you can easily understand what's missing, prepare a PR. You can ping developers of course, but it's better to avoid to ping for too easy issues that we can directly fix.
- [ ] If needed, push the recent changes to `Manager-5.2` branches, such as the `web.version` bump, and fixes/changes found with tito-wrapper.
- [ ] Create the JIRA ticket, with placeholders for the IDs (this is needed by ION squad too)
- [ ] Confirm that the PR for the documentation is merged, and translators warned
- [ ] Merge the PR for the translations with the option `Merge pull request`
- [ ] Ask the Ion Squad to promote salt and bundle versions where needed (not needed for MUs without salt/client tools). Remember that we have an **[agreement on how and when to submit salt](https://docs.google.com/document/d/140wx3yvFk1klXiHMzBI-cKf4s-Z2nzycGWS2KC5qUvA/edit?tab=t.n3b3dzwib4ba#heading=h.nanxbkpjv2xi)**.
  - [ ] Tell them to add to the submit message the ID of the Jira ticket in the form `ijsc#MSQA-$ID`, for example, `ijsc#MSQA-808`
  - [ ] Ask them to confirm if `osc -A https://api.suse.de rdiff SUSE:SLE-15-SP7:Update:Products:MultiLinuxManager52:Update salt Devel:Galaxy:Manager:5.2` is the expected diff for classic salt since relengs should submit to `SUSE:SLE-15-SP7:Update:Products:MultiLinuxManager52:Update` (it should be the same set of changes that Ion will prepare for `SUSE:SLE-15-SP7:Update` . IMPORTANT: This submission should be done by releng as per agreement, not by Ion
  - [ ] remember that relengs
    - [ ] submit the bundle to the 5.2 client tools while the classic salt submission is handled by the Ion squad, and that for SLE 16 and SL Micro 6.2, the client tools are now managed via the new Git workflow, therefore bundles need to be submitted using git PRs.
  - [ ] Add all the IDs (and notes, if any), to the JIRA ticket, and ping the Maintenance Team at [#discuss-susemamanager-maintenance](https://app.slack.com/client/T02863RC2AC/C02DEF2U0E5)
- [ ] Check all the relevant [5.2 CI tests for the 5.2 version](https://jenkins.mgr.suse.de/view/By%20Version/view/Manager%205.2/): everything should be green, or otherwise submission must be approved by the RRTG

# TODO during the submission window

Add more tasks if needed (for example, asking Maintenace to change the channel definitions).

## Prerequisites for the submissions

- [ ] Check all the relevant [5.2 CI tests for the 5.2 version](https://jenkins.mgr.suse.de/view/By%20Version/view/Manager%205.2/): everything should be green, in particular the acceptance testsuites ([Podman](https://jenkins.mgr.suse.de/job/manager-5.2-dev-acceptance-tests-podman/) and [RKE2](https://jenkins.mgr.suse.de/job/manager-5.2-dev-acceptance-tests-RKE2/)) or otherwise submission must be approved by the RRTG
- [ ] Tag everything with `tito tag`. Do **NOT** tag if the version has not been already bumped in `web/conf/rhn_web.conf` (`web.version.uyuni`), as requested in one of the previous points.
- [ ] Check that the Jenkins synchronization jobs ([manager-5.2-releng-2obs](https://ci.suse.de/view/Manager/view/Manager-5.2/job/manager-5.2-releng-2obs/) and [manager-5.2-releng-uyunitools-2obs](https://ci.suse.de/view/Manager/view/Manager-5.2/job/manager-5.2-releng-uyunitools-2obs/)) successfully mirrored the GitHub changes to the internal Gitea server (src.suse.de). In the new workflow, these jobs no longer create Submit Requests in OBS; instead, they automatically push code commits directly to the relevant Gitea repositories (on `src.suse.de`).
- [ ] Refresh the MU service branches:
  - [ ] refresh the MU service branches we use for the submissions by running the script [refresh_mu_branches.sh](https://gitlab.suse.de/galaxy/suma-release-tools/-/blob/master/refresh_mu_branches.sh?ref_type=heads) from `suma-release-tools` GitLab repo. Before running the tool, read the README file and check the help. We now use several git repos on `src.suse.de/Galaxy` and, for working with the  the script `refresh_mu_branches.sh`,  you need to have a clone of them. The script has some logic for guessing the remote to use, but it could be good to set a remote for push and fetch called `galaxy` and with remote being:
    - [ ] Client tools packages:`gitea@src.suse.de:Galaxy/MLMTools.git`
    - [ ] Extensions packages: `gitea@src.suse.de:Galaxy/SUSE_Multi-Linux_Manager-packages.git`
    - [ ] Extensions definitions: `gitea@src.suse.de:Galaxy/SUSE_Multi-Linux_Manager.git`
  - [ ] Refresh the client tools packages in [MLMTools](https://src.suse.de/Galaxy/MLMTools/src/branch/mu_devel-stable) from your clone: `refresh_mu_branches.sh -b devel-stable -t mu_devel-stable -r galaxy -s merge --dry-run -l` -> you can remove the `--dry-run` if the first run is fine. :) Always check the git status and eventually use a second terminal to keep the refresh running while you check the changes.
  - [ ] Refresh the extensions packages in [SUSE_Multi-Linux_Manager-packages](https://src.suse.de/Galaxy/SUSE_Multi-Linux_Manager-packages/src/branch/mu_devel_mlm-5.2/) from your clone: `refresh_mu_branches.sh -b devel_mlm-5.2 -t mu_devel_mlm-5.2 -r galaxy -s merge --dry-run -l` -> you can remove the `--dry-run` if the first run is fine. :) Always check the git status and eventually use a second terminal to keep the refresh running while you check the changes.
  - [ ] Refresh the extensions in [SUSE_Multi-Linux_Manager](https://src.suse.de/Galaxy/SUSE_Multi-Linux_Manager/src/branch/mu_devel_sle15-5.2/) from your clone: `refresh_mu_branches.sh -b devel_sle15-5.2 -t mu_devel_sle15-5.2 -r galaxy -s merge --dry-run -l` -> you can remove the `--dry-run` if the first run is fine. :) Always check the git status and eventually use a second terminal to keep the refresh running while you check the changes.

## Prepare the submissions

patch-creator doesn't require anymore a local checkout of the IBS projects or underlying git repos. It runs consuming the needed online resources and, where needed it will consume temp git repos. There's no need to create temp folder to run patch-creator since the artifacts generated for each run will be created in a custom folder named after the name of the specified source project. Just, be careful to not re-run the tool from multiple palces or you will get a set of nested folders ;)

As always, carefully review the `WARNINGS` log, the `Maintenancerequest.sh` submit script and the pregenerated patchinfos. If the product is a git workflow based one, patch-creator will generate PRs, otherwise it will generate mainteance requests.

- [ ] Prepare the submissions for the extensions based on 15-SP7: `patch-creator -s Devel:Galaxy:Manager:5.2:MU:MLM-Products-SLE15 -j MSQA-1062 -P -m 5.2.2 -A`
- [ ] Prepare the submissions for the extensions based on SL Micro 6.2. Before running the script, check with Maintenance wich is the MI where they merged the containers changes. The example here is `SUSE:Maintenance:47560`: `patch-creator -s Devel:Galaxy:Manager:5.2:MU:MLM-Products -j MSQA-1062 -P -m 5.2.2 -A -i 47560`.
- [ ] Prepare the submissions for the client tools. In this case, we call patch-creator with the name of the IBS project of the client tool products, and it will resolve under the hood the set of packages to consume and the target project for the submission. See the examples, but please, refer to `patch-creator --help` ;)
  - [ ] **EL10** client tools, use: `patch-creator -s Devel:Galaxy:Manager:Stable:MU:MLMTools-EL10 -P -m 5.2.2 -j MSQA-1062 -A -n 15` -> here we batch the submissions in blocks of 15 sources as requested by autobuild
  - [ ] **EL9** client tools use: `patch-creator -s Devel:Galaxy:Manager:Stable:MU:MLMTools-EL9 -P -m 5.2.2 -j MSQA-1062 -A -n 15` -> here we batch the submissions in blocks of 15 sources as requested by autobuild
  - [ ] **EL8** client tools use: `patch-creator -s Devel:Galaxy:Manager:Stable:MU:MLMTools-EL8 -P -m 5.2.2 -j MSQA-1062 -A -n 15` -> here we batch the submissions in blocks of 15 sources as requested by autobuild
  - [ ] **EL7** client tools use: `patch-creator -s Devel:Galaxy:Manager:Stable:MU:MLMTools-EL7 -P -m 5.2.2 -j MSQA-1062 -A -n 15` -> here we batch the submissions in blocks of 15 sources as requested by autobuild
  - [ ] **SLE12** client tools use: `patch-creator -s Devel:Galaxy:Manager:Stable:MU:MLMTools-SLE12 -P -m 5.2.2 -j MSQA-1062 -A -n 15` -> here we batch the submissions in blocks of 15 sources as requested by autobuild. Please note, in this client tool we have usually extra submissions for monitoring packages going to SLE codestreams. Carefully review the generated submit script and patchinfos.
  - [ ] **SLE15** client tools use: `patch-creator -s Devel:Galaxy:Manager:Stable:MU:MLMTools-SLE15 -P -m 5.2.2 -j MSQA-1062 -A -n 15` -> here we batch the submissions in blocks of 15 sources as requested by autobuild. Please note, in this client tool we have usually extra submissions for monitoring packages going to SLE codestreams. Carefully review the generated submit script and patchinfos.
  - [ ] **Debian 13** client tools use: `patch-creator -s Devel:Galaxy:Manager:Stable:MU:MLMTools-Debian13 -P -m 5.2.2 -j MSQA-1062 -A -n 15` -> here we batch the submissions in blocks of 15 sources as requested by autobuild.
  - [ ] **Ubuntu22.04** client tools use: `patch-creator -s Devel:Galaxy:Manager:Stable:MU:MLMTools-Ubuntu22.04 -P -m 5.2.2 -j MSQA-1062 -A -n 15` -> here we batch the submissions in blocks of 15 sources as requested by autobuild.
  - [ ] **Ubuntu24.04** client tools use: `patch-creator -s Devel:Galaxy:Manager:Stable:MU:MLMTools-Ubuntu24.04 -P -m 5.2.2 -j MSQA-1062 -A -n 15` -> here we batch the submissions in blocks of 15 sources as requested by autobuild.
  - [ ] **Ubuntu26.04** client tools use: `patch-creator -s Devel:Galaxy:Manager:Stable:MU:MLMTools-Ubuntu26.04 -P -m 5.2.2 -j MSQA-1062 -A -n 15` -> here we batch the submissions in blocks of 15 sources as requested by autobuild.
  - [ ] For submitting to **SL Micro 6 client tools**, remember that you can't use `patch-creator`; instead use the script `submit-mlm-clienttools-slmicro6.sh` that will explain step by step what to submit and how. This is needed inly until the SL Micro 6 client tools are not going to be migrated to the full git workflow with submodules.
- [ ] Add all the IDs (and notes, if any), to the JIRA ticket, and ping the Maintenance Team at [#discuss-susemamanager-maintenance](https://app.slack.com/client/T02863RC2AC/C02DEF2U0E5)
- [ ] Once autobuild approves all MRs, create the `Manager-5.2-MU-X.Y.Z` branch and push it.
- [ ] Before unlocking the branches `SUSE/spacewalk:Manager-5.2` and `SUSE/uyuni-tools:Manager-5.2`, consider PRs for merge that became ready during the branch freeze looking for the ["merge-candidate" label](https://github.com/SUSE/spacewalk/pulls?q=is%3Apr+is%3Aopen+label%3Amerge-candidate) or ["merge-candidate" label for uyuni-tools](https://github.com/SUSE/uyuni-tools/pulls?q=is%3Apr+is%3Aopen+label%3Amerge-candidate) or ping reviewers to take care of it.
- [ ] Unlock the branches
  - [ ] [Edit the branch protection rule](https://github.com/SUSE/spacewalk/settings/branch_protection_rules/80278870) for the `Manager-5.2` branch  on `SUSE/spacewalk`.
    - [ ] Ensure that the checkbox `Restrict who can push to matching branches` is marked
    - [ ] Rename the `Branch name pattern` from `Manager-5.2` to `BRANCH-TO-BE-LOCKED-FOR-MU-52` and save the rule
  - [ ] [Edit the branch protection rule](https://github.com/SUSE/spacewalk/settings/branch_protection_rules/80278870) for the branch `Manager-5.2` on `SUSE/uyuni-tools`.
    - [ ] Ensure that the checkbox `Restrict who can push to matching branches` is marked
    - [ ] Rename the `Branch name pattern` from `Manager-5.2` to `BRANCH-TO-BE-LOCKED-FOR-MU-52` and save the rule
- [ ] Send an email to galaxy-devel@suse.de informing that the branches `SUSE/spacewalk:Manager-5.2` and `SUSE/uyuni-tools:Manager-5.2` are unlocked , and adjust the topic on the slack channel [#team-multi-linux-manager](https://suse.slack.com/archives/C02D78LLS04)
- [ ] Add links to the patchinfos on top of this issue, and send for the PO with a link to this issue, and the deadline for the PRs for the release notes. PO will provide:
  - [ ] A PR for [`release-notes-multi-linux-manager` on branch `devel_mlm-5.2`](https://src.suse.de/Galaxy/release-notes-multi-linux-manager/src/branch/devel_mlm-5.2/)
  - [ ] A PR for [`release-notes-multi-linux-manager-proxy` on branch `devel_mlm-5.2`](https://src.suse.de/Galaxy/release-notes-multi-linux-manager-proxy/src/branch/devel_mlm-5.2/)
- [ ] Submit the release notes
- [ ] Create the GitHub issues for the submission and release of the next MU.
