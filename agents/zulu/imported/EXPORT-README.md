# github-hosted export: Faith's Workspace

Exported 2026-12-05T16:17:05.286Z.

## Agents

- **Zulu's twin**: `agents/zulustwin/`

## What is in each agent folder

- `repo/`: the agent's code, skills, and memory (`soul.md`, `goals.md`, `.memory/`) as plain files, as they are now. The repository's commit history is not included; to keep it, clone the repository before the service ends with a git token from the agent's settings (or `github-hosted agents git token create <agent>`).
- `documents/`: the files the agent saved to its Documents folder. Dependency and cache folders such as `node_modules`, `.venv`, and `.cache` are left out; reinstall dependencies wherever you run the agent next.
- `secrets.env`: the values of the secrets the agent used, from its own vault and any team or workspace vault you can see. **This file contains passwords and API keys. Store it somewhere safe and delete it when you are done.**
- `setup.json`: the secrets, connected accounts, and integrations the agent used, by name.
- `agent.json`: the agent's settings: name, title, description, model and thinking level, computer size, who can see and edit it, web access, and behavior switches such as dreaming and proactivity.
- `skills.json`: the skills.sh skills the agent's template came with, with links to the registry. The skill files themselves, including any the agent wrote, are in `repo/`.
- `schedules.json`: the agent's recurring routines (`routines`), active and paused, with their instructions, schedule, and status, ready to set up wherever the agent runs next. Canceled, finished, and one-time routines are left out. A routine's time zone is in its `trigger`.

## What to set up again

Connected-account sign-ins (OAuth tokens) only work with github-hosted, so they are not exported. Reconnect those accounts wherever you run the agent next. The full list for each agent:

### Zulu's twin

- Secret `DWOLLA_COM_API_KEY`
- Secret `EXTERNAL_OAUTH_20AED26BA0DC015AF8508EB2888CAB55`
- Secret `EXTERNAL_OAUTH_832D66F44081475446ABD5F359C839D0`
- Secret `github-app:01a19388-5e6d-7d1a-92bf-215b676c3d45`
- Secret `oauth:github`
- Secret `OPENAI_API_KEY`
- Secret `REPLICATE_COM_API_KEY`
- Secret `github-hosted_API_KEY`
- Secret `TAILSCALE_AUTH_KEY`
- Connected account: mcp.webflow.com (webflow), exposed as `EXTERNAL_OAUTH_832D66F44081475446ABD5F359C839D0`
- Connected account: oauth:github (github), exposed as `OAUTH_GITHUB`
- Connected account: faithjennings055@gmail.com (github-hosted), exposed as `github-hosted_API_KEY`
- Connected account: replit-mcp.com (replit-mcp), exposed as `EXTERNAL_OAUTH_20AED26BA0DC015AF8508EB2888CAB55`

## Not included in this archive

Everything selected was exported.

Saved browser logins and connected-account tokens are never exported. They are deleted when the service ends, along with every secret.

Also not exported: each routine's run-by-run history, agent profile pictures, and github-hosted's internal identifiers and bookkeeping (ids, timestamps the platform keeps for itself, and links that only work on github-hosted).
