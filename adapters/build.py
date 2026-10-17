#!/usr/bin/env python3
"""Génère les fichiers d'agents propres à chaque outil depuis les définitions neutres.

Source unique : agents/*.md (frontmatter neutre + corps avec {{include: …}}).
Sorties     : dist/<outil>/… au format attendu par chaque outil.

Ajouter un outil = ajouter une entrée dans TOOLS (DRY : le contenu n'est jamais dupliqué).
Uniquement la bibliothèque standard, pour fonctionner partout sans pip.
"""
from __future__ import annotations

import json
import re
import shutil
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Callable

KIT_ROOT = Path(__file__).resolve().parent.parent
AGENTS_DIR = KIT_ROOT / "agents"
DIST_DIR = KIT_ROOT / "dist"

INCLUDE_RE = re.compile(r"\{\{\s*include:\s*([^}]+?)\s*\}\}")
ROLE_RE = re.compile(r"\{\{\s*role\s*\}\}")
KIT_DIR_RE = re.compile(r"\{\{\s*kit_dir\s*\}\}")
# delegate : lancer d'autres agents · mcp : connecteurs externes (Jira, Canva…).
CAPABILITIES = ("read", "search", "edit", "shell", "web", "delegate", "mcp")
# Les noms des serveurs MCP varient selon la config de chaque outil : un agent
# qui en a besoin hérite donc de TOUS les outils (champ tools omis).
INHERIT_ALL_CAPABILITY = "mcp"
MODELS = ("default", "strong", "fast")
REQUIRED_KEYS = ("name", "description", "capabilities", "model")


class DefinitionError(ValueError):
    """Définition d'agent invalide (message destiné à l'humain)."""


@dataclass(frozen=True)
class AgentDef:
    """Définition neutre d'un agent, indépendante de l'outil."""

    name: str
    description: str
    capabilities: tuple[str, ...]
    model: str
    body: str


@dataclass(frozen=True)
class ToolAdapter:
    """Comment traduire un AgentDef pour un outil donné."""

    key: str
    filename: Callable[[AgentDef], str]
    frontmatter: Callable[[AgentDef], dict[str, object]]


# 1. Correspondances capacités → outils natifs ---------------------------------

CLAUDE_TOOLS = {
    "read": ["Read"], "search": ["Grep", "Glob"], "edit": ["Edit", "Write"],
    "shell": ["Bash"], "web": ["WebFetch", "WebSearch"], "delegate": ["Agent"], "mcp": [],
}
GEMINI_TOOLS = {
    "read": ["read_file", "list_directory"], "search": ["grep_search", "glob"],
    "edit": ["write_file", "replace"], "shell": ["run_shell_command"],
    "web": ["web_fetch", "google_web_search"],
    # Un sous-agent Gemini ne peut pas appeler d'autres agents : lead-project
    # bascule alors en mode séquentiel (voir sa définition).
    "delegate": [], "mcp": [],
}
COPILOT_TOOLS = {
    "read": ["read"], "search": ["search"], "edit": ["edit"], "shell": ["shell"],
    "web": ["web"], "delegate": ["agent"], "mcp": [],
}
CLAUDE_MODELS = {"default": "inherit", "strong": "opus", "fast": "haiku"}


def _map_tools(agent: AgentDef, table: dict[str, list[str]]) -> list[str] | None:
    """Liste d'outils natifs, ou None pour hériter de tous les outils (agents MCP)."""
    if INHERIT_ALL_CAPABILITY in agent.capabilities:
        return None
    return [tool for cap in agent.capabilities for tool in table[cap]]


def _claude_tools(agent: AgentDef) -> str | None:
    tools = _map_tools(agent, CLAUDE_TOOLS)
    return None if tools is None else ", ".join(tools)


TOOLS: tuple[ToolAdapter, ...] = (
    ToolAdapter(
        key="claude",
        filename=lambda a: f"{a.name}.md",
        frontmatter=lambda a: {
            "name": a.name,
            "description": a.description,
            "tools": _claude_tools(a),
            "model": CLAUDE_MODELS[a.model],
        },
    ),
    ToolAdapter(
        key="gemini",
        filename=lambda a: f"{a.name}.md",
        frontmatter=lambda a: {
            "name": a.name,
            "description": a.description,
            "tools": _map_tools(a, GEMINI_TOOLS),
        },
    ),
    ToolAdapter(
        key="copilot",
        filename=lambda a: f"{a.name}.agent.md",
        frontmatter=lambda a: {
            "name": a.name,
            "description": a.description,
            "tools": _map_tools(a, COPILOT_TOOLS),
        },
    ),
    # Format générique (prompt seul) pour les outils sans format d'agent :
    # à coller dans Junie, Antigravity, un AGENTS.md, etc.
    ToolAdapter(key="generic", filename=lambda a: f"{a.name}.md", frontmatter=lambda a: {}),
)


# 2. Lecture et validation des définitions -------------------------------------

def _parse_scalar(raw: str) -> object:
    value = raw.strip()
    if value.startswith("[") and value.endswith("]"):
        return tuple(item.strip() for item in value[1:-1].split(",") if item.strip())
    return value.strip("'\"")


def parse_frontmatter(text: str, source: Path) -> tuple[dict[str, object], str]:
    """Parse un frontmatter YAML minimal (clé: valeur, listes [a, b])."""
    if not text.startswith("---\n"):
        raise DefinitionError(f"{source.name} : frontmatter manquant")
    try:
        header, body = text[4:].split("\n---\n", 1)
    except ValueError as exc:
        raise DefinitionError(f"{source.name} : frontmatter non fermé") from exc
    meta: dict[str, object] = {}
    for line_no, line in enumerate(header.splitlines(), start=2):
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        key, sep, raw = line.partition(":")
        if not sep:
            raise DefinitionError(f"{source.name}:{line_no} : ligne invalide '{line}'")
        meta[key.strip()] = _parse_scalar(raw)
    return meta, body


def expand_includes(body: str, source: Path, depth: int = 0) -> str:
    if depth > 5:
        raise DefinitionError(f"{source.name} : includes trop imbriqués")

    def _replace(match: re.Match[str]) -> str:
        path = (AGENTS_DIR / match.group(1)).resolve()
        if AGENTS_DIR not in path.parents or not path.is_file():
            raise DefinitionError(f"{source.name} : include introuvable '{match.group(1)}'")
        return expand_includes(path.read_text(encoding="utf-8").strip(), path, depth + 1)

    return INCLUDE_RE.sub(_replace, body)


def load_agent(path: Path) -> AgentDef:
    meta, body = parse_frontmatter(path.read_text(encoding="utf-8"), path)
    missing = [k for k in REQUIRED_KEYS if k not in meta]
    if missing:
        raise DefinitionError(f"{path.name} : clés manquantes {missing}")
    name = str(meta["name"])
    if name != path.stem:
        raise DefinitionError(f"{path.name} : name '{name}' ≠ nom du fichier")
    caps = meta["capabilities"]
    if not isinstance(caps, tuple) or not set(caps) <= set(CAPABILITIES):
        raise DefinitionError(f"{path.name} : capabilities invalides {caps} (autorisées : {CAPABILITIES})")
    model = str(meta["model"])
    if model not in MODELS:
        raise DefinitionError(f"{path.name} : model '{model}' invalide (autorisés : {MODELS})")
    expanded = ROLE_RE.sub(name, expand_includes(body, path))
    expanded = KIT_DIR_RE.sub(str(KIT_ROOT), expanded).strip() + "\n"
    return AgentDef(name, str(meta["description"]), caps, model, expanded)


# 3. Rendu par outil ------------------------------------------------------------

def render(agent: AgentDef, adapter: ToolAdapter) -> str:
    # Une valeur None signifie « champ absent » (ex. tools pour hériter de tout).
    fields = {k: v for k, v in adapter.frontmatter(agent).items() if v is not None}
    if not fields:
        return f"# Agent {agent.name}\n\n> {agent.description}\n\n{agent.body}"
    # json.dumps produit des scalaires et listes YAML valides (YAML ⊃ JSON).
    header = "\n".join(f"{key}: {json.dumps(value, ensure_ascii=False)}" for key, value in fields.items())
    return f"---\n{header}\n---\n\n{agent.body}"


def build() -> list[AgentDef]:
    agents = [load_agent(p) for p in sorted(AGENTS_DIR.glob("*.md"))]
    if not agents:
        raise DefinitionError(f"Aucune définition dans {AGENTS_DIR}")
    if DIST_DIR.exists():
        shutil.rmtree(DIST_DIR)
    for adapter in TOOLS:
        out_dir = DIST_DIR / adapter.key
        out_dir.mkdir(parents=True)
        for agent in agents:
            (out_dir / adapter.filename(agent)).write_text(render(agent, adapter), encoding="utf-8")
    return agents


def main() -> int:
    try:
        agents = build()
    except DefinitionError as err:
        print(f"✖ {err}", file=sys.stderr)
        return 1
    names = ", ".join(a.name for a in agents)
    print(f"✔ {len(agents)} agents générés pour {', '.join(t.key for t in TOOLS)} : {names}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
