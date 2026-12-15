"""Realm tech-support router. Classification only; executes nothing.

Routes a support query to the owning realm agent from agents/registry.json.
Privileged/destructive remediation stays behind operator confirmation and
Heimdall policy checks in the agent specs.
"""
import json
import os

_REGISTRY = os.path.join(os.path.dirname(__file__), "..", "agents", "registry.json")


def load_registry(path=_REGISTRY):
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def route(query, registry=None):
    """Return the best-matching realm agent dict, or Zulu orchestrator."""
    registry = registry or load_registry()
    words = set(query.lower().replace("-", " ").split())
    best, best_score = None, 0
    for agent in registry["agents"]:
        score = len(words & set(agent["keywords"]))
        if score > best_score:
            best, best_score = agent, score
    if best is None:
        return {"id": "zulu", "realm": "Orchestrator", "spec": "agents/zulu/AGENT.md"}
    return best
