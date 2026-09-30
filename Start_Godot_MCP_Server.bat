@echo off
setlocal
cd /d "%~dp0"
set "GODOT_MCP_TRANSPORT=http"
set "GODOT_MCP_HTTP_HOST=127.0.0.1"
set "GODOT_MCP_HTTP_PORT=9090"
set "GODOT_MCP_PROJECT_DIR=%~dp0"
if not defined GODOT_MCP_GODOT_BIN set "GODOT_MCP_GODOT_BIN=%USERPROFILE%\Desktop\Godot_v4.7.2-stable_win64.exe"
if not defined GODOT_MCP_SERVER_BIN set "GODOT_MCP_SERVER_BIN=%USERPROFILE%\Documents\Codex\godot-mcp\bin\godot-editor-mcp.exe"
if not exist "%GODOT_MCP_SERVER_BIN%" (
  echo Godot MCP server not found: "%GODOT_MCP_SERVER_BIN%"
  exit /b 1
)
"%GODOT_MCP_SERVER_BIN%"
if errorlevel 1 echo Godot MCP stopped with an error.
