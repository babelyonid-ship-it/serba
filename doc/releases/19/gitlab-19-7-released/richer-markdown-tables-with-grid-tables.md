---
title: Create richer Markdown tables with grid tables
stage: plan
level: secondary
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
documentation_link: "../../../user/markdown/#grid-tables"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/460864
categories: [ Markdown ]
weight: 50
---

In previous versions of GitLab, you had to write each Markdown table cell on a single line.
To build a complex table, you had to use HTML.

Now you can use [grid tables](../../../user/markdown.md#grid-tables) in GitLab Flavored Markdown. With grid tables, you can:

- Create cells that span rows or columns.
- Add lists, task lists, and multiple paragraphs to a cell.
- Add header and footer rows.
- Control the width of each column.

The rich text editor does not keep grid tables.
When you save from the rich text editor, it rewrites grid tables as Markdown or HTML tables, even if you didn't change them.
