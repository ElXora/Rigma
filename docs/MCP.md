# Rigma MCP server

Rigma can run a Model Context Protocol server on your phone so AI tools on the same Wi-Fi can read and edit your designs.

- Transport: Streamable HTTP, JSON responses, stateless. Endpoint `POST /mcp`. No streaming/SSE.
- Protocol versions: 2025-11-25, 2025-06-18, 2025-03-26, 2024-11-05 (negotiated on `initialize`).
- Security: every request needs `Authorization: Bearer <token>`. Browser requests with a foreign `Origin` are rejected. The token is created on first launch and can be regenerated. Traffic is plain HTTP on the local network, so use a trusted Wi-Fi and turn the server off when finished.
- Permissions (More > MCP): **Read**, **Edit**, **Export**. A blocked call returns a clear error to the AI.
- Status is honest: "Listening, no client yet" until an authorized client has made a request, then "Connected: <client name>" for 5 minutes after its last call. **Test connection** sends real requests to the server and reports the result.
- The server only runs while Rigma is open (Android may pause it in the background).

## Connect

Claude Code:

```
claude mcp add --transport http rigma http://PHONE_IP:8765/mcp --header "Authorization: Bearer TOKEN"
```

Claude Desktop (needs Node.js) in `claude_desktop_config.json`:

```json
{
  "mcpServers": {
    "rigma": {
      "command": "npx",
      "args": ["-y", "mcp-remote", "http://PHONE_IP:8765/mcp", "--allow-http", "--header", "Authorization:${RIGMA_AUTH}"],
      "env": { "RIGMA_AUTH": "Bearer TOKEN" }
    }
  }
}
```

The MCP screen fills in your address and token for you. Web-based connectors that need a public HTTPS address cannot reach a phone on your Wi-Fi.

## Tools

Read: `list_projects`, `get_design`, `search_assets`, `list_templates`, `list_components`
Edit: `create_project`, `add_element`, `update_element`, `delete_element`, `move_layer`, `group_elements`, `ungroup_element`, `add_asset`, `create_project_from_template`, `add_component`
Export: `export_roblox`

If the project is open in the editor, AI edits appear live and can be undone with the editor's Undo. Otherwise the saved project is edited.
