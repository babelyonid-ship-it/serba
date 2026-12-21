---
title: Find database problems before you upgrade
stage: database_excellence
level: secondary
tier: [ Free, Premium, Ultimate ]
offering: [ self_managed ]
documentation_link: "../../../update/plan_your_upgrade/#check-database-health"
work_item: "https://gitlab.com/groups/gitlab-org/-/work_items/23918"
categories: [ Database ]
weight: 50
---

A missing index, a GitLab object in the wrong schema, or a cleanup backlog
can make a database migration fail partway through an upgrade.
In the **Admin** area, you can check the database before and after an upgrade:

- In GitLab 19.6 and later, use **Database pre-upgrade checks** to find missing tables, indexes,
  foreign keys, sequences, and GitLab objects in more than one schema of the search path.
- In GitLab 19.7 and later, use **Database diagnostics** to check for pending migrations and
  confirm that an upgrade is complete.
  The page also includes a backlog check for loose foreign keys,
  which warns when the cleanup of deleted records falls behind.
