---
name: QE - Full Build Validation
about: QE - Use this template for a the automated full BV
title: "Automated full BV of {{VERSION}} on {{HOST_OS}}"
labels: ["qe-squad", "build validation", "{{VERSION}}"]
projects: ["SUSE/32"]
assignees: ''

---

## Information

- Start date:
- End date:
- Resubmissions:

---

- Jenkins pipeline:
  - _Delete the line of the version you are not testing_
  - [5.2](https://jenkins.mgr.suse.de/job/manager-5.2-sles-qe-build-validation/)
  - [5.1](https://jenkins.mgr.suse.de/job/manager-5.1-sles-qe-build-validation/)
- Server URL:

---

## Links

- [Step-by-step guide](https://confluence.suse.com/display/SUSEMANAGER/QE+Build+Validation)
- [Automated tests](https://confluence.suse.com/display/SUSEMANAGER/Automated+tests)
- [Pipeline parameters](https://confluence.suse.com/display/SUSEMANAGER/The+new+BV+pipeline)

---

## Preparation

- [ ] Clean up the old environment
- [ ] Check the mirror
- [ ] JSON creation (go through the JSON file before using it)

## Proxy and Monitoring

- [ ] Proxy setup
- [ ] Monitoring server setup

## Client Bootstrap and Smoke Tests

- [ ] All supported systems were bootstrapped and passed smoke tests
  - [ ] Client bootstrap stage
  - [ ] Client smoke tests

## Migration Tests

- [ ] Product and Salt migration tests
  - [ ] SLES 15 SP5 minion → SLES 16.1
  - [ ] SLES 15 SP6 minion → SLES 16.1
  - [ ] SLES 15 SP7 minion → SLES 16.1
  - [ ] SLES 16.0 minion → SLES 16.1
  - [ ] SLES 16.0 SSH minion → SLES 16.1
  - [ ] SL Micro 6.2 minion → SLES 16.1
  - [ ] SLE Micro 5.4 → 5.5
  - [ ] SLE Micro 5.5 → SL Micro 6.2
  - [ ] openSUSE Leap 16.1 aarch64 minion → SLE 16.1
  - [ ] openSUSE Leap 16.1 aarch64 SSH minion → SLE 16.1
  - [ ] RHEL 7 minion → Liberty LTSS 7
  - [ ] RHEL 7 SSH minion → Liberty LTSS 7
  - [ ] RHEL 8, 9, 10 minions → Liberty 8, 9, 10 (Liberate)
  - [ ] RHEL 8, 9, 10 SSH minions → Liberty 8, 9, 10 (Liberate)
  - [ ] OS Salt → Salt Bundle

## Retail

- [ ] SLES 15 SP6
- [ ] SLES 15 SP7

---

## Legend

- Selected checkbox means, we tested it and the testing is completed with no
  pending blockers to be verified as fixed in a resubmission
- :white_check_mark: : Test/verification was successful
- :x: : Test/verification was not successful
- :test_tube: : Test failed due to test suite issue but succeed manually
- If multiple emotes: task was run several times
  - Example: :x: :white_check_mark: = first run failed, second run passed (resubmission)
  - Example: In case of a blocker, we should wait for the fix and retest -> :x:
    and not checked checkbox. In case of non-blocker -> :x: and checked
    checkbox.
