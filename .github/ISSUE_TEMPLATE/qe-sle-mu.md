---
name: QE - SLE Maintenance Updates
about: Use this template for the SLE Maintenance updates role
title: "SLE Maintenance Update Testing Week {{WEEK_NUMBER}}"
labels: ["qe-squad", "sle-maintenance-update"]
projects: ["SUSE/32"]
assignees: ''

---

## Tasks
Validate a Maintenance Incident depending on its content.

- Work with the [QAM Workflow](https://qe-hub.mgr.suse.de/qam-manager) in the QE Hub
- Incoming SLE MUs can be found on [smelt.suse.de](https://smelt.suse.de/overview/?7=qam-manager#testing)
- For all SLE MUs that have the `susemanager-releng` reviewer tag, please also ping `@susemanager-releng` on Slack after your approval

## Links

- **Server/Proxy dependencies** (examples: `tomcat`, `apache2`, `log4j`, `hibernate`, etc ):
  - [manager-5.2-qe-mi-validation-bci](https://jenkins.mgr.suse.de/job/manager-5.2-qe-mi-validation-bci/)
  - [manager-5.1-qe-mi-validation-bci](https://jenkins.mgr.suse.de/job/manager-5.1-qe-mi-validation-bci/)
- **Mgr-Tools dependencies** (examples: `podman`, `netavark`, etc)
  - [manager-5.2-qe-mi-validation-mgrtools](https://jenkins.mgr.suse.de/job/manager-5.2-qe-mi-validation-mgrtools/)
  - [manager-5.1-qe-mi-validation-mgrtools](https://jenkins.mgr.suse.de/job/manager-5.1-qe-mi-validation-mgrtools/)
- Additional information: [QE SLE Maintenance Updates](https://confluence.suse.com/display/SUSEMANAGER/QE+SLE+Maintenance+Updates)
