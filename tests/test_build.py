#!/usr/bin/env python3
"""Tests du générateur d'agents (adapters/build.py).

Le build s'exécute dans une copie temporaire du kit : le dist/ réel n'est
jamais touché. Bibliothèque standard uniquement.
    python3 tests/test_build.py
"""
from __future__ import annotations

import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

KIT = Path(__file__).resolve().parent.parent


def _frontmatter(text: str) -> dict[str, str]:
    """Frontmatter brut d'un fichier généré (clé → valeur JSON non décodée)."""
    if not text.startswith("---\n"):
        return {}
    header = text[4:].split("\n---\n", 1)[0]
    return dict(line.split(": ", 1) for line in header.splitlines())


class BuildTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.tmp = Path(tempfile.mkdtemp(prefix="agents-kit-"))
        for name in ("agents", "adapters", "templates"):
            shutil.copytree(KIT / name, cls.tmp / name)
        result = subprocess.run(
            [sys.executable, str(cls.tmp / "adapters" / "build.py")],
            capture_output=True, text=True, check=False,
        )
        if result.returncode != 0:
            raise AssertionError(f"build.py a échoué : {result.stderr}")
        cls.dist = cls.tmp / "dist"

    @classmethod
    def tearDownClass(cls) -> None:
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def read(self, tool: str, filename: str) -> str:
        return (self.dist / tool / filename).read_text(encoding="utf-8")

    # 1. Tous les agents sont générés pour tous les outils -------------------
    def test_every_agent_built_for_every_tool(self) -> None:
        names = sorted(p.stem for p in (self.tmp / "agents").glob("*.md"))
        self.assertIn("lead-project", names)
        for tool, suffix in (("claude", ".md"), ("gemini", ".md"), ("copilot", ".agent.md"), ("generic", ".md")):
            built = sorted(p.name.removesuffix(suffix) for p in (self.dist / tool).iterdir())
            self.assertEqual(built, names, tool)

    # 2. Plus aucun marqueur de gabarit non résolu ---------------------------
    def test_no_unresolved_placeholders(self) -> None:
        for path in self.dist.rglob("*.md"):
            self.assertNotRegex(path.read_text(encoding="utf-8"), r"\{\{", str(path))

    def test_kit_dir_is_absolute_path_of_kit(self) -> None:
        body = self.read("generic", "lead-project.md")
        self.assertIn(f"{self.tmp}/dist/generic/", body)
        self.assertTrue((self.tmp / "templates" / "cadrage" / "brief.md").is_file())

    # 3. Capacité delegate ---------------------------------------------------
    def test_delegate_maps_to_native_agent_tool(self) -> None:
        self.assertIn("Agent", _frontmatter(self.read("claude", "lead-project.md"))["tools"])
        self.assertIn('"agent"', _frontmatter(self.read("copilot", "lead-project.agent.md"))["tools"])
        # Gemini : un sous-agent ne peut pas en appeler d'autres → aucun outil ajouté.
        self.assertNotIn("agent", _frontmatter(self.read("gemini", "lead-project.md"))["tools"].lower())

    # 4. Capacité mcp : le champ tools est omis (héritage de tous les outils) -
    def test_mcp_agents_inherit_all_tools(self) -> None:
        for name in ("jira-pilot", "canva-designer"):
            for tool, filename in (("claude", f"{name}.md"), ("gemini", f"{name}.md"), ("copilot", f"{name}.agent.md")):
                fm = _frontmatter(self.read(tool, filename))
                self.assertEqual(fm["name"], f'"{name}"')
                self.assertNotIn("tools", fm, f"{tool}/{filename}")

    # 5. Les agents existants gardent des outils restreints ------------------
    def test_non_mcp_agents_keep_explicit_tools(self) -> None:
        fm = _frontmatter(self.read("claude", "dev-backend.md"))
        self.assertEqual(fm["tools"], '"Read, Grep, Glob, Edit, Write, Bash"')
        self.assertIn('"web"', _frontmatter(self.read("copilot", "cdc-benchmark.agent.md"))["tools"])

    # 6. Les includes partagés sont bien insérés -----------------------------
    def test_shared_includes_expanded(self) -> None:
        body = self.read("generic", "cdc-risques.md")
        self.assertIn("Conventions des livrables de cadrage", body)
        self.assertRegex(self.read("generic", "cdc-relecteur.md"), re.compile(r"Plan type du cahier des charges"))


if __name__ == "__main__":
    unittest.main(verbosity=2)
