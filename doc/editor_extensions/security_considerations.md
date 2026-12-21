---
stage: AI Clients
group: Duo Client SDK
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
description: Security considerations for using GitLab editor extensions and CLI tools with local agent execution.
title: Security considerations for editor extensions and CLI tools
---

GitLab editor extensions and CLI tools can run AI agents in your local environment.
Understand the security implications and follow best practices to protect your development environment.

## Local agent execution risks

When editor extensions and CLI tools execute agents locally, the agents run without container
isolation and have direct access to your system resources.

The [local sandbox](local_sandbox.md) reduces these risks, but does not
remove them. The sandbox is turned off by default.

### File system access

Agents have different file access levels depending on the operation type.

#### File operations

{{< history >}}

- Operations on files that match `.gitignore` rules [introduced](https://gitlab.com/gitlab-org/editor-extensions/gitlab-lsp/-/releases/v10.7.0) in GitLab Language Server 10.7.0 and GitLab Duo CLI 10.7.0 during the GitLab 19.7 release.

{{< /history >}}

Agents can perform read, write, edit, search, and list operations on files inside your workspace folder,
including files that match `.gitignore` rules.
A symbolic link works only when its target is also inside the workspace folder.

File operations do not work on these sensitive paths:

- Secrets and credentials: `.env` and `.env.*` (except `.env.example`), `.ssh`, `.gnupg`, `.docker`,
  and `Dockerfile.secrets`
- Git internals: `.git`
- Editor and IDE configuration: `.vscode`, `.idea`, `.vim`, `.vimrc`, `.config/nvim`, `.emacs.d`,
  `.sublime-project`, `.sublime-workspace`, `.settings`, and `.metadata`
- GitLab Duo configuration: `.gitlab/duo` and `.gitlab/rules`

Project [context exclusions](../user/duo_agent_platform/context.md#manage-context-exclusions) also apply
on a best-effort basis.

Searches skip hidden files, common dependency and build output directories like `node_modules`,
and paths listed in `.ignore` or `.rgignore` files.
To work with one of these files, give the agent its path.

These restrictions are guardrails, not a security boundary.
To restrict what agents can read, write, and reach on the network, turn on the local sandbox.

#### Shell operations on files

Shell commands that agents run can access all files, including files outside your workspace folder
and the sensitive paths that file operations do not work on.

### Environment variable access

Agents have access to all environment variables in your shell session except for the following:

- `CI_JOB_TOKEN`
- `GITLAB_OAUTH_TOKEN`
- `DUO_WORKFLOW_SERVICE_TOKEN`

### System resources

Agents have access to the following system resources:

- Network requests: Agents can make network requests from your workstation.
- Process execution: Agents can execute commands in your shell environment.

### Security threats

Because isolation is not in place, the following threats are possible:

- Prompt injection: Malicious prompts manipulate agent behavior and execute unintended actions.
- Agent compromise: Compromised agents provide access to your workstation resources.
- Data exfiltration: Any data on your workstation, including sensitive data such as passwords,
  source code, and personal files, can be stolen.
- Lateral movement: Exposed credentials enable access to other systems and services.

## Recommended security practices

To protect your development environment, follow these security best practices.

### Turn on the local sandbox

Turn on the [local sandbox](local_sandbox.md) to restrict what agents and
local MCP servers can read, write, and reach on the network.

### Review tool calls before approval

When agents request your approval to execute actions, carefully review each tool call before approving.

Verify that:

- Commands and file operations match your intended task.
- File paths are within expected directories, including symlink target files.
- Command arguments do not include unexpected flags or parameters.
- Sensitive file access and network requests are necessary for the task.

Your administrator can control whether you can approve tools once for a session, instead of approving each invocation. For more information, see
[tool approvals](../user/gitlab_duo_chat/agentic_chat.md#tool-approvals).

If you use the GitLab Duo CLI in headless mode, tool calls are approved automatically. Use headless
mode with caution and in a controlled sandbox environment, such as a development container.

### Verify MCP server sources and permissions

To use Model Context Protocol (MCP) servers securely with GitLab Duo:

- Enable MCP servers from trusted sources only.
- Review the permissions and capabilities that each MCP server requests.
- Review what data MCP servers can access before you enable them.
- Regularly audit which MCP servers are enabled in your environment.

### Use development containers for isolation

Use development containers to mitigate local execution risks.

For GitLab Duo CLI users, headless mode bypasses manual tool approvals, so development containers
are especially important.

Development containers provide:

- Process isolation: Run agents in an isolated container environment, not directly on your host machine.
- Limited file system access: Configure containers to restrict access to only necessary files.
- Credential isolation: Manage credentials separately and inject them into the container as needed.
- Network isolation: Restrict container networking to limit external access.

The GitLab for VS Code extension is compatible with VS Code Dev Containers. For more
information, see [use the extension in a Visual Studio Code Dev Container](visual_studio_code/setup.md#install-in-a-visual-studio-code-dev-container).
