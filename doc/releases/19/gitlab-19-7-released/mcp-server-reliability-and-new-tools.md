---
title: New MCP tools and reliability fixes
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: agent_foundations
documentation_link: "../../../user/model_context_protocol/mcp_server_tools/"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/267734
categories: [ Agent Tools ]
co_create: true
weight: 100
---

Several MCP server tools are now more capable and reliable:

- [`validate_ci_file`](../../../user/model_context_protocol/mcp_server_tools_ci.md#validate_ci_file) lints a `.gitlab-ci.yml` file before you commit it. ([Parth Sharma](https://gitlab.com/dankparth), [MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/267734))
- [`delete_pipeline`](../../../user/model_context_protocol/mcp_server_tools_ci.md#delete_pipeline) deletes a pipeline. Agents can now find this action in the tools list. ([Priyanshu Jha](https://gitlab.com/CodewithJha), [MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/274395))
- [`get_pipeline`](../../../user/model_context_protocol/mcp_server_tools_ci.md#get_pipeline) hints how long to wait before you poll again. ([Pavan Kumar Sadashiv](https://gitlab.com/hrlpavan), [MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/264863))
- [`get_pipeline`](../../../user/model_context_protocol/mcp_server_tools_ci.md#get_pipeline) returns working pipeline and job links when GitLab runs under a relative URL root. ([Soham Sarode](https://gitlab.com/sohamsarode2312), [MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/274887))
- [`save_work_item`](../../../user/model_context_protocol/mcp_server_tools_work_items.md#save_work_item) can clear a milestone. ([Arman Bishnoi](https://gitlab.com/armanbishnoi.official), [MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/267013))
- [`save_note`](../../../user/model_context_protocol/mcp_server_tools_core.md#save_note) and [`save_merge_request_review`](../../../user/model_context_protocol/mcp_server_tools_merge_requests.md#save_merge_request_review) can start a resolvable merge request thread. ([Deepak Reddy Gathpa](https://gitlab.com/DeepakReddyG), [MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/278292))
- [`save_merge_request`](../../../user/model_context_protocol/mcp_server_tools_merge_requests.md#save_merge_request) no longer fails when an older client uses the previous argument format to create a merge request. ([Deepak Reddy Gathpa](https://gitlab.com/DeepakReddyG), [MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/277242))
- [`get_merge_request`](../../../user/model_context_protocol/mcp_server_tools_merge_requests.md#get_merge_request) says when a large diff leaves out changed files. ([Deepak Reddy Gathpa](https://gitlab.com/DeepakReddyG), [MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273385))
- [`get_merge_request`](../../../user/model_context_protocol/mcp_server_tools_merge_requests.md#get_merge_request) and [`get_work_item`](../../../user/model_context_protocol/mcp_server_tools_work_items.md#get_work_item) page through notes correctly when a client sends conflicting page sizes. ([Deepak Reddy Gathpa](https://gitlab.com/DeepakReddyG), [MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/262007))
- [`accept_merge_request`](../../../user/model_context_protocol/mcp_server_tools_merge_requests.md#accept_merge_request) suggests the merge train instead of an immediate merge when an auto-merge strategy fails on a project with merge trains (GitLab Premium and Ultimate). ([Deepak Reddy Gathpa](https://gitlab.com/DeepakReddyG), [MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/277562))
- [`accept_merge_request`](../../../user/model_context_protocol/mcp_server_tools_merge_requests.md#accept_merge_request) and `save_merge_request_review` point agents to the right field for the merge request head SHA. ([Priyanshu Jha](https://gitlab.com/CodewithJha), [MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/274392))
- Tools return a clear rate-limited result, instead of a generic error, when you are throttled. ([Deepak Reddy Gathpa](https://gitlab.com/DeepakReddyG), [MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273332))
- Common misnamed tool calls, such as `get_file_contents`, now resolve to the right tool. ([Aryann Dwivedi](https://gitlab.com/aryanndwivedi2403), [MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/268028))
