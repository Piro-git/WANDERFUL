"""Send every prompt in prompts.json once to each assistant and save the full answers.

    python3 run_assistants.py [EMPTY_DIR]

Each call is a fresh session in an empty folder, with no tools and no web search:
- Claude Sonnet 5.5 through the Claude Code CLI (`claude -p --tools ""`), not the Claude app.
- GPT-6.2-sol through the Codex CLI (`codex exec`, user config ignored, web search, apps, plugins and subagents
  shell, subagents disabled), not the ChatGPT app. A first attempt with the shell left on was discarded: the model
  used curl to search the web. An answer is now rejected if any tool call other than listing (empty) MCP resources shows up;
  the saved header lists every call.
Both CLIs add their own system prompt, so answers may differ from the consumer apps.
Answers already saved are skipped, so the script never asks twice.
"""
import concurrent.futures
import datetime
import json
import pathlib
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).parent
ASSISTANTS = {
    'claude-sonnet-5-5': lambda text, cwd: (subprocess.run(
        ['claude', '-p', '--model', 'claude-sonnet-5-5', '--tools', '', '--strict-mcp-config', text],
        cwd=cwd, capture_output=True, text=True, timeout=900, check=True, stdin=subprocess.DEVNULL).stdout, []),
    'gpt-6.2-sol': lambda text, cwd: codex(text, cwd),
}


HARMLESS = {'mcp_tool_call: list_mcp_resources', 'mcp_tool_call: list_mcp_resource_templates'}


def codex(text, cwd):
    run = subprocess.run(
        ['codex', 'exec', '--json', '--skip-git-repo-check', '--ignore-user-config', '-m', 'gpt-6.2-sol',
         '-c', 'model_reasoning_effort="high"', '-c', 'web_search="disabled"', '--disable', 'apps',
         '--disable', 'plugins', '--disable', 'multi_agent', '--disable', 'shell_tool', '--disable', 'unified_exec',
         '-s', 'read-only', text],
        cwd=cwd, capture_output=True, text=True, timeout=1500, check=True, stdin=subprocess.DEVNULL)
    answer, calls = '', []
    for line in run.stdout.splitlines():
        event = json.loads(line) if line.startswith('{') else {}
        item = event.get('item', {}) if event.get('type') == 'item.completed' else {}
        if item.get('type') == 'agent_message':
            answer = item['text']
        elif item:
            calls.append(f"{item.get('type')}: {str(item.get('command') or item.get('tool') or '')[:200]}")
    # Asking which resources exist reads nothing from outside; any other call rejects the answer.
    if [call for call in calls if call not in HARMLESS]:
        raise RuntimeError(f'tool calls despite the settings: {calls}')
    return answer, calls


def ask(prompt, name):
    target = HERE / 'answers' / f"{prompt['id']}.{name}.md"
    if target.exists():
        return f'skip {target.name}'
    with tempfile.TemporaryDirectory(dir=sys.argv[1] if len(sys.argv) > 1 else None) as cwd:
        asked = datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%d %H:%M UTC')
        answer, calls = ASSISTANTS[name](prompt['text'], cwd)
    if not answer.strip():
        raise RuntimeError(f'empty answer for {target.name}')
    used = '; '.join(calls) if calls else 'none'
    target.write_text(f"<!-- assistant: {name} · asked: {asked} · web search off · tool calls: {used} -->\n\n"
                      f"## Prompt\n\n{prompt['text']}\n\n## Answer\n\n{answer.strip()}\n")
    return f'saved {target.name}'


prompts = json.loads((HERE / 'prompts.json').read_text())['prompts']
with concurrent.futures.ThreadPoolExecutor(4) as pool:
    jobs = [pool.submit(ask, p, n) for p in prompts for n in ASSISTANTS]
    for job in concurrent.futures.as_completed(jobs):
        try:
            print(job.result(), flush=True)
        except Exception as error:
            print('failed', error, flush=True)
