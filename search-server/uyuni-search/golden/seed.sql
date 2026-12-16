-- SPDX-FileCopyrightText: 2026 SUSE LLC
--
-- SPDX-License-Identifier: GPL-2.0-only
--
-- Synthetic data for the comparison of the old and the new search server. Run as a superuser on a throwaway
-- database with the Uyuni schema, see README.md. Foreign keys are not checked, ids start at 5000000.
-- Deterministic, no random(): running it twice on an empty database gives the same data.

SET session_replication_role = replica;

DELETE FROM rhnChannelErrata; DELETE FROM rhnChannelPackage; DELETE FROM rhnErrataCVE; DELETE FROM rhnCVE;
DELETE FROM rhnTrustedOrgs; DELETE FROM rhnChannel; DELETE FROM rhnUserServerPerms; DELETE FROM pxtsessions;
DELETE FROM web_contact; DELETE FROM rhnXccdfIdent; DELETE FROM rhnServerCustomDataValue;
DELETE FROM rhnCustomDataKey; DELETE FROM rhnSnapshotTag; DELETE FROM rhnTag; DELETE FROM rhnTagName;
DELETE FROM rhnDevice; DELETE FROM rhnServerNetAddress4; DELETE FROM rhnServerNetInterface;
DELETE FROM rhnServerLocation; DELETE FROM rhnServerDmi; DELETE FROM rhnCPU; DELETE FROM rhnRam;
DELETE FROM rhnServerInfo; DELETE FROM rhnServer; DELETE FROM rhnErrata; DELETE FROM rhnPackage;
DELETE FROM rhnPackageArch; DELETE FROM rhnPackageEVR; DELETE FROM rhnPackageName; DELETE FROM rhnIndexerWork;

-- ---------------------------------------------------------------- packages: 20000 in 140 names, 4 archs
INSERT INTO rhnPackageArch (id, label, name, arch_type_id) VALUES
    (5000001, 'x86_64', 'x86_64', 1), (5000002, 'noarch', 'noarch', 1),
    (5000003, 'aarch64', 'aarch64', 1), (5000004, 's390x', 's390x', 1);

INSERT INTO rhnPackageName (id, name)
SELECT 5000000 + row_number() OVER (), base || suffix
  FROM unnest(ARRAY['kernel','glibc','openssl','python3','vim','bash','systemd','zypper','libxml2','curl',
                    'nginx','apache2','postgresql','java','salt','firefox','gcc','binutils','util-linux',
                    'openssh']) AS base,
       unnest(ARRAY['','-devel','-doc','-libs','-tools','-utils','-static']) AS suffix;

INSERT INTO rhnPackageEVR (id, epoch, version, release, evr)
SELECT 5000000 + g, CASE WHEN g % 10 = 0 THEN '1' END,
       (1 + g % 9) || '.' || (g % 30) || '.' || g, ((g % 5) + 1) || '.' || (g % 3),
       ROW(NULL, 'x', 'x', 'rpm')::evr_t
  FROM generate_series(1, 20000) g;

INSERT INTO rhnPackage (id, name_id, evr_id, package_arch_id, package_size, checksum_id, summary, description)
SELECT 5000000 + g, 5000001 + (g % 140), 5000000 + g, 5000001 + ((g / 7) % 4), 1000 + g, 5000000 + g,
       (ARRAY['The Linux kernel','A library for handling XML','Command line tool for transferring data',
              'Development files for the library','Documentation for the package','Utilities for system
               administration','Secure shell client and server','Text editor','Configuration management',
              'Web server','Database server','Java runtime environment'])[1 + g % 12],
       'Package number ' || g || '. ' ||
       (ARRAY['This package provides the main binaries and libraries.','Contains header files and static
              libraries needed to build applications.','Ships the manual pages and the HTML documentation.',
              'Includes tools to manage and monitor the service.'])[1 + g % 4]
  FROM generate_series(1, 20000) g;

-- ---------------------------------------------------------------- errata: 3000, 1000 CVEs
INSERT INTO rhnErrata (id, advisory, advisory_type, advisory_name, advisory_rel, product, synopsis, solution,
                       description, topic, notes, issue_date, update_date)
SELECT 5000000 + g, 'SUSE-' || (ARRAY['SU','RU','FU'])[1 + g % 3] || '-' || (2020 + g % 6) || ':' || g,
       (ARRAY['Security Advisory','Bug Fix Advisory','Product Enhancement Advisory'])[1 + g % 3],
       'SUSE-' || (ARRAY['SU','RU','FU'])[1 + g % 3] || '-' || (2020 + g % 6) || ':' || g, 1,
       (ARRAY['SUSE Linux Enterprise Server 15','openSUSE Leap 15.5','SUSE Manager Server 4.3'])[1 + g % 3],
       (ARRAY['Important','Moderate','Low','Critical'])[1 + g % 4] || ': ' ||
           (ARRAY['security update for the Linux kernel','security update for openssl',
                  'bug fix update for python3','recommended update for zypper','security update for curl',
                  'security update for postgresql'])[1 + g % 6],
       'Update the affected packages with the package manager.',
       'This update fixes the following issues: a flaw in ' ||
           (ARRAY['the kernel scheduler','the TLS handshake','the import machinery','the solver',
                  'URL parsing','the query planner'])[1 + g % 6] || ' (CVE-' || (2020 + g % 6) || '-' ||
           (1000 + g % 1000) || ').',
       'Topic of advisory ' || g,
       CASE WHEN g % 4 = 0 THEN 'Reboot required after installation.' END,
       TIMESTAMPTZ '2020-01-01' + (g || ' days')::interval, TIMESTAMPTZ '2020-01-01' + (g || ' days')::interval
  FROM generate_series(1, 3000) g;

INSERT INTO rhnCVE (id, name) SELECT 5000000 + g, 'CVE-' || (2020 + g % 6) || '-' || (1000 + g)
  FROM generate_series(0, 999) g;
INSERT INTO rhnErrataCVE (errata_id, cve_id)
SELECT 5000000 + g, 5000000 + (g % 1000) FROM generate_series(1, 3000) g;

-- ---------------------------------------------------------------- systems: 500
INSERT INTO rhnServer (id, org_id, digital_server_id, server_arch_id, os, release, secret, name, hostname,
                       description, running_kernel, info, created)
SELECT 5000000 + g, 1 + g % 2, 'ID-' || g, 1, 'SLES', '15', 'secret',
       (ARRAY['web','db','app','build','mail','cache','ci'])[1 + g % 7] || '-' || lpad(g::text, 3, '0'),
       (ARRAY['web','db','app','build','mail','cache','ci'])[1 + g % 7] || '-' || lpad(g::text, 3, '0') ||
           (ARRAY['.example.com','.lab.suse.de','.prod.example.org'])[1 + g % 3],
       (ARRAY['Production web server','Database for the shop','Application server','Build host for packages',
              'Mail relay','Cache node','Continuous integration worker'])[1 + g % 7],
       (ARRAY['5.14.21-150500.55','5.3.18-150300.59','6.4.0-150600.23'])[1 + g % 3],
       CASE WHEN g % 5 = 0 THEN 'Owned by team ' || (g % 9) END,
       now() - ((g % 700) || ' days')::interval
  FROM generate_series(1, 500) g;
INSERT INTO rhnServerInfo (server_id, checkin)
SELECT 5000000 + g, now() - ((g % 90) || ' days')::interval - ((g % 24) || ' hours')::interval
  FROM generate_series(1, 500) g;
INSERT INTO rhnRam (id, server_id, ram, swap)
SELECT 5000000 + g, 5000000 + g, (ARRAY[1024,2048,4096,8192,16384,32768,65536])[1 + g % 7],
       (ARRAY[0,1024,2048,4096])[1 + g % 4] FROM generate_series(1, 500) g;
INSERT INTO rhnCPU (id, server_id, cpu_arch_id, mhz, nrcpu, model, vendor, family, flags, bogomips)
SELECT 5000000 + g, 5000000 + g, 1, (ARRAY['1800.0','2400.5','2993.7','3500.0'])[1 + g % 4], 1 + g % 16,
       (ARRAY['Intel(R) Xeon(R) CPU E5-2680 v4','AMD EPYC 7452','Intel(R) Core(TM) i7-9700'])[1 + g % 3],
       (ARRAY['GenuineIntel','AuthenticAMD'])[1 + g % 2], '6', 'fpu vme sse4_2 avx2', '4800.00'
  FROM generate_series(1, 500) g;
INSERT INTO rhnServerDmi (id, server_id, vendor, system, product, bios_vendor, bios_version, bios_release,
                          asset, board)
SELECT 5000000 + g, 5000000 + g, (ARRAY['Dell Inc.','HPE','Lenovo','QEMU'])[1 + g % 4],
       (ARRAY['PowerEdge R740','ProLiant DL380','ThinkSystem SR650','Standard PC'])[1 + g % 4],
       'Product ' || g % 8, (ARRAY['Dell Inc.','American Megatrends','SeaBIOS'])[1 + g % 3], '2.' || g % 10,
       '01/01/2021', 'asset-' || g, '0WX' || g
  FROM generate_series(1, 500) g;
INSERT INTO rhnServerLocation (id, server_id, machine, rack, room, building, address1, city, state, country)
SELECT 5000000 + g, 5000000 + g, 'M' || g, 'rack-' || g % 12, 'room-' || g % 4,
       (ARRAY['HQ','Annex','Datacenter 1'])[1 + g % 3], 'Maxfeldstrasse ' || g % 50,
       (ARRAY['Nuremberg','Prague','Provo'])[1 + g % 3], (ARRAY['Bavaria','Prague','Utah'])[1 + g % 3],
       (ARRAY['DE','CZ','US'])[1 + g % 3]
  FROM generate_series(1, 500) g;
INSERT INTO rhnServerNetInterface (id, server_id, name, is_primary)
SELECT 5000000 + g, 5000000 + g, 'eth0', 'Y' FROM generate_series(1, 500) g;
INSERT INTO rhnServerNetAddress4 (interface_id, address)
SELECT 5000000 + g, '10.' || (g % 4) || '.' || (g / 250) || '.' || (g % 250) FROM generate_series(1, 500) g;

INSERT INTO rhnDevice (id, server_id, class, bus, detached, device, driver, description, prop1, prop2)
SELECT 5000000 + g, 5000001 + g % 500, (ARRAY['NETWORK','VIDEO','USB','CDROM','HD'])[1 + g % 5],
       (ARRAY['PCI','USB','SCSI'])[1 + g % 3], 0, 'dev' || g,
       (ARRAY['e1000e','i915','xhci_hcd','sr_mod','nvme'])[1 + g % 5],
       (ARRAY['Intel Corporation 82540EM Gigabit Ethernet Controller','VGA compatible controller',
              'USB 3.0 xHCI host controller','DVD-ROM drive','NVM Express controller'])[1 + g % 5],
       (ARRAY['8086','10de','1022'])[1 + g % 3], '10' || g % 90
  FROM generate_series(1, 1500) g;

-- ---------------------------------------------------------------- snapshot tags, custom info, XCCDF
INSERT INTO rhnTagName (id, name) SELECT 5000000 + g, (ARRAY['before-upgrade','after-upgrade','golden-image',
       'pre-patch','stable'])[1 + g % 5] || '-' || g FROM generate_series(1, 30) g;
INSERT INTO rhnTag (id, name_id, org_id) SELECT 5000000 + g, 5000000 + g, 1 FROM generate_series(1, 30) g;
INSERT INTO rhnSnapshotTag (snapshot_id, tag_id, server_id)
SELECT 5000000 + g, 5000001 + g % 30, 5000001 + g % 500 FROM generate_series(1, 800) g;

INSERT INTO rhnCustomDataKey (id, org_id, label, description)
SELECT 5000000 + g, 1, (ARRAY['owner','location','ticket','cost-center','contact'])[g], 'Custom key ' || g
  FROM generate_series(1, 5) g;
INSERT INTO rhnServerCustomDataValue (server_id, key_id, value)
SELECT 5000001 + g % 500, 5000001 + (g % 5), (ARRAY['team platform','rack 12 slot 3','INC' || g,
       'CC-' || (1000 + g % 40),'ops@example.com'])[1 + g % 5] FROM generate_series(1, 1500) g
ON CONFLICT DO NOTHING;

INSERT INTO rhnXccdfIdent (id, identsystem_id, identifier)
SELECT 5000000 + g, 1, 'CVE-' || (2015 + g % 11) || '-' || (1000 + g) FROM generate_series(1, 5000) g;

-- ---------------------------------------------------------------- visibility: 2 orgs, 2 users each
INSERT INTO web_contact (id, org_id, login, login_uc, password) VALUES
    (5000001, 1, 'admin1', 'ADMIN1', 'x'), (5000002, 1, 'user1', 'USER1', 'x'),
    (5000003, 2, 'admin2', 'ADMIN2', 'x'), (5000004, 2, 'user2', 'USER2', 'x');
INSERT INTO pxtsessions (id, value, web_user_id, expires) VALUES
    (7000000000001, 'a', 5000001, 9999999999), (7000000000002, 'b', 5000002, 9999999999),
    (7000000000003, 'c', 5000003, 9999999999), (7000000000004, 'd', 5000004, 9999999999);
-- 7000000000099 is no session: expired or unknown

INSERT INTO rhnChannel (id, org_id, channel_arch_id, label, basedir, name, summary, channel_access) VALUES
    (5000001, 1, 1, 'org1-public', '/', 'Org 1 public', 'x', 'public'),
    (5000002, 2, 1, 'org2-public', '/', 'Org 2 public', 'x', 'public'),
    (5000003, 1, 1, 'org1-private', '/', 'Org 1 private', 'x', 'private');
INSERT INTO rhnTrustedOrgs (org_id, org_trust_id) VALUES (1, 1), (2, 2);
-- packages (k = g / 11, so that a package name, which repeats every 140, is spread over all cases):
-- k mod 5 = 0 in no channel, 1-2 in org 1, 3 in org 2, 4 in org 2 and org 1 private
INSERT INTO rhnChannelPackage (channel_id, package_id)
SELECT CASE WHEN (g / 11) % 5 IN (1, 2) THEN 5000001 WHEN (g / 11) % 5 = 3 THEN 5000002 ELSE 5000003 END,
       5000000 + g FROM generate_series(1, 20000) g WHERE (g / 11) % 5 <> 0
UNION ALL SELECT 5000002, 5000000 + g FROM generate_series(1, 20000) g WHERE (g / 11) % 5 = 4;
INSERT INTO rhnChannelErrata (channel_id, errata_id)
SELECT CASE WHEN (g / 3) % 3 = 0 THEN 5000001 WHEN (g / 3) % 3 = 1 THEN 5000002 ELSE 5000003 END, 5000000 + g
  FROM generate_series(1, 3000) g WHERE (g / 5) % 7 <> 0;
-- systems: user 1 and 2 of org 1 see the even ones, org 2 users the odd ones, user 2 and 4 see only a third
INSERT INTO rhnUserServerPerms (user_id, server_id)
SELECT u, 5000000 + g FROM generate_series(1, 500) g, (VALUES (5000001), (5000002), (5000003), (5000004)) v(u)
 WHERE (u IN (5000001, 5000002) AND g % 2 = 0 AND (u = 5000001 OR g % 3 = 0))
    OR (u IN (5000003, 5000004) AND g % 2 = 1 AND (u = 5000003 OR g % 3 = 0));

RESET session_replication_role;
ANALYZE;
