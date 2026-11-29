#!/usr/bin/env python3
"""Negative tests for tools/validate_data.py.

Each case copies data/ and tools/ to a temp folder, breaks one rule, and expects the validator to fail
with a message that contains the given text. The unbroken data must pass.
"""
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def edit(path, fn):
    doc = json.loads(path.read_text())
    fn(doc)
    path.write_text(json.dumps(doc, indent=2) + "\n")


def run(tmp):
    return subprocess.run([sys.executable, str(tmp / "tools" / "validate_data.py")], capture_output=True, text=True)


def case(name, expect, mutate):
    with tempfile.TemporaryDirectory() as t:
        tmp = Path(t)
        shutil.copytree(ROOT / "data", tmp / "data")
        shutil.copytree(ROOT / "tools", tmp / "tools")
        mutate(tmp / "data")
        res = run(tmp)
        ok = res.returncode == 1 and expect in res.stdout
        print(("PASS " if ok else "FAIL ") + name)
        if not ok:
            print(res.stdout[-800:])
        return ok


def add_base(d, new):
    (d / "bases" / (new["id"].replace("base.", "", 1) + ".json")).write_text(json.dumps(new, indent=2) + "\n")


def sub(**kw):
    base = {"id": "base.test", "name": "Test", "status": "planned", "sprite_rig": "sprite_rig.test",
            "sprite_set": "sprite_set.test", "gait": "x", "required_animations": ["idle"], "spectrum": "green", "footprint": "standard"}
    base.update(kw)
    return base


def main():
    with tempfile.TemporaryDirectory() as t:
        tmp = Path(t)
        shutil.copytree(ROOT / "data", tmp / "data")
        shutil.copytree(ROOT / "tools", tmp / "tools")
        res = run(tmp)
        good = res.returncode == 0
        print(("PASS " if good else "FAIL ") + "unbroken data passes")
        if not good:
            print(res.stdout[-800:])
    results = [good]
    results.append(case("body type without a sprite rig", "needs sprite_rig",
        lambda d: add_base(d, {k: v for k, v in sub().items() if k != "sprite_rig"})))
    results.append(case("body type without a spectrum", "needs spectrum",
        lambda d: add_base(d, {k: v for k, v in sub().items() if k != "spectrum"})))
    results.append(case("body type with an unknown color", "unknown or missing spectrum",
        lambda d: add_base(d, sub(spectrum="pink"))))
    results.append(case("body type without a footprint", "needs a footprint class",
        lambda d: add_base(d, {k: v for k, v in sub().items() if k != "footprint"})))
    results.append(case("footprint with an unknown class", "is not a footprint class",
        lambda d: add_base(d, sub(footprint="huge"))))
    results.append(case("footprint class that was removed (tall)", "is not a footprint class",
        lambda d: add_base(d, sub(footprint="tall"))))
    results.append(case("footprint_by_tag is no longer allowed", "footprint_by_tag",
        lambda d: add_base(d, sub(footprint_by_tag={"small": "standard"}))))
    results.append(case("base type with a sprite rig", "a base type has no sprite_rig",
        lambda d: edit(d / "bases/humanoid.human.json", lambda b: b.update(sprite_rig="sprite_rig.x.y"))))
    results.append(case("base type with a spectrum", "a base type has no spectrum",
        lambda d: edit(d / "bases/humanoid.human.json", lambda b: b.update(spectrum="red"))))
    results.append(case("base type without a height", "needs a height range",
        lambda d: edit(d / "bases/humanoid.human.json", lambda b: b.pop("height"))))
    results.append(case("body type with a height", "only a base type has a height range",
        lambda d: edit(d / "bases/beast.json", lambda b: b.update(height=json.loads((d / "bases/humanoid.human.json").read_text())["height"]))))
    results.append(case("body type with base types and its own footprint", "base types carry it",
        lambda d: edit(d / "bases/humanoid.json", lambda b: b.update(footprint="standard"))))
    results.append(case("base type under a base type", "too deep",
        lambda d: add_base(d, {"id": "base.humanoid.human.mini", "name": "Mini", "parent": "base.humanoid.human", "status": "planned", "footprint": "standard"})))
    results.append(case("override not in the body type list", "is not in the required animations",
        lambda d: edit(d / "bases/humanoid.human.json", lambda b: b.update(animation_overrides=["fly"]))))
    results.append(case("spectrum set is not the six colors", "the colors must be",
        lambda d: edit(d / "spectrums.json", lambda s: s.pop())))
    results.append(case("color in use has no drop entry", "has no drop entry",
        lambda d: edit(d / "drops.json", lambda x: x.pop(0))))
    results.append(case("drop for a color nobody uses", "no body type uses it",
        lambda d: edit(d / "drops.json", lambda x: x.append({"source": "wild_enemy", "match": "body_type_color", "spectrum": "purple", "chance": 0.03, "amount_min": 1, "amount_max": 3}))))
    results.append(case("two drop entries for one color", "more than one drop entry",
        lambda d: edit(d / "drops.json", lambda x: x.append(dict(x[0])))))
    results.append(case("drop from a boss", "Spectrums drop only from wild enemies",
        lambda d: edit(d / "drops.json", lambda x: x[0].update(source="boss"))))
    results.append(case("craft Spectrum is not the form's color", "craft Spectrum must be",
        lambda d: edit(d / "forms/hawk.json", lambda f: f["unlock"]["craft"]["spectrum"].update(id="red"))))
    results.append(case("two starters in one body type", "more than one starter",
        lambda d: edit(d / "forms/ember_fox.json", lambda f: f.update(starter=True, base="base.beast"))))
    results.append(case("active color with no starter", "has no starter form",
        lambda d: edit(d / "forms/human.json", lambda f: f.update(starter=False))))
    results.append(case("height range does not match the variation", "height min_m should be",
        lambda d: edit(d / "bases/humanoid.human.json", lambda b: b["height"].update(min_m=1.2))))
    results.append(case("morph that uses the turn", "must not use the turn",
                        lambda d: edit(d / "morph_rules.json", lambda m: m.update({"uses_turn": True}))))
    results.append(case("two morphs per round", "greater than the maximum",
                        lambda d: edit(d / "morph_rules.json", lambda m: m.update({"morphs_per_round": 2}))))
    results.append(case("morph input lock", "must not lock input",
                        lambda d: edit(d / "morph_rules.json", lambda m: m.update({"input_lock_s": 0.5}))))
    results.append(case("battle zones overlap", "zones must run left to right",
                        lambda d: edit(d / "battle_rules.json", lambda m: m["zones"]["middle"].update({"col_min": 1}))))
    results.append(case("battle map too crowded", "too many obstacles",
                        lambda d: edit(d / "battle_rules.json", lambda m: m["generation"]["obstacle_count"].update({"max": 40}))))
    results.append(case("too many enemies for the start zone", "enemy start zone is too small",
                        lambda d: edit(d / "battle_rules.json", lambda m: m["sides"]["enemy"].update({"max": 20}))))
    results.append(case("preset rule with an unknown option", "unknown option",
                        lambda d: edit(d / "presets" / "kite.json", lambda m: m["rules"][0].update({"option": "teleport"}))))
    results.append(case("preset rule with a target the option does not allow", "needs a target from its allowed list",
                        lambda d: edit(d / "presets" / "kite.json", lambda m: m["rules"][1].update({"target": "own_start_zone"}))))
    results.append(case("preset rule with a target on a no-target option", "takes no target",
                        lambda d: edit(d / "presets" / "defensive.json", lambda m: m["rules"][3].update({"target": "self"}))))
    results.append(case("player preset in the built-in folder", "built-in templates",
                        lambda d: edit(d / "presets" / "kite.json", lambda m: m.update({"source": "player"}))))
    results.append(case("preset rule missing its value", "if and only if",
                        lambda d: edit(d / "presets" / "defensive.json", lambda m: m["rules"][0].pop("value"))))
    results.append(case("preset loop over 20 actions", "is too long",
                        lambda d: edit(d / "presets" / "kite.json", lambda m: m.update({"rules": m["rules"] * 5}))))
    results.append(case("loop maximum above 20", "must not be above 20",
                        lambda d: edit(d / "battle_rules.json", lambda m: m["player_presets"].update({"max_actions_per_loop": 30}))))
    results.append(case("default on blocked is wait", "default_on_blocked must be skip",
                        lambda d: edit(d / "battle_rules.json", lambda m: m["player_presets"].update({"default_on_blocked": "wait"}))))
    results.append(case("bad on_blocked value", "is not one of",
                        lambda d: edit(d / "presets" / "kite.json", lambda m: m["rules"][0].update({"on_blocked": "sulk"}))))
    def add_variant(d, **kw):
        form = json.loads((d / "forms" / "human.json").read_text())
        form.update({"id": "form.test_variant", "name": "Test Variant", "variant_of": "form.human", "starter": False,
                     "unlock": {"type": "free"}, "default_skin": "skin.test_variant.default"})
        form.pop("limited", None)
        form.update(kw)
        (d / "forms" / "test_variant.json").write_text(json.dumps(form, indent=2) + "\n")
        skin = json.loads((d / "skins" / "human.default.json").read_text())
        skin.update({"id": "skin.test_variant.default", "name": "Test Variant"})
        (d / "skins" / "test_variant.default.json").write_text(json.dumps(skin, indent=2) + "\n")
    results.append(case("variant with the same look as its base", "its own default_skin",
                        lambda d: add_variant(d, variant_of="form.human", default_skin="skin.human.default")))
    results.append(case("variant of an unknown form", "unknown form form.nobody",
                        lambda d: add_variant(d, variant_of="form.nobody")))
    results.append(case("variant on a different body type", "same body type node",
                        lambda d: add_variant(d, base="base.beast")))
    results.append(case("variant that points to itself", "makes a loop",
                        lambda d: add_variant(d, variant_of="form.test_variant")))
    def add_chain(d, n):
        parent = "form.human"
        for i in range(1, n + 1):
            fid = f"form.chain{i}"
            form = json.loads((d / "forms" / "human.json").read_text())
            form.update({"id": fid, "name": f"Chain{i}", "variant_of": parent, "starter": False,
                         "unlock": {"type": "free"}, "default_skin": f"skin.chain{i}.default"})
            form.pop("limited", None)
            (d / "forms" / f"chain{i}.json").write_text(json.dumps(form, indent=2) + "\n")
            skin = json.loads((d / "skins" / "human.default.json").read_text())
            skin.update({"id": f"skin.chain{i}.default", "name": f"Chain{i}"})
            (d / "skins" / f"chain{i}.default.json").write_text(json.dumps(skin, indent=2) + "\n")
            parent = fid
    results.append(case("variants nested too deep", "levels deep, above the maximum",
                        lambda d: add_chain(d, 4)))
    results.append(case("base form over the stat budget", "outside the budget",
                        lambda d: (edit(d / "stat_budget.json", lambda m: m.update(status="draft")),
                                   edit(d / "forms" / "orc.json", lambda m: m.update(base_stats={"speed": 5, "power": 20, "defense": 5})))))
    results.append(case("morph with health in base stats", "hp",
                        lambda d: edit(d / "forms" / "human.json", lambda m: m.update(base_stats={"hp": 100, "speed": 1, "power": 1, "defense": 1}))))
    results.append(case("player pools without spirit", "missing pool spirit",
                        lambda d: edit(d / "player_stats.json", lambda m: m.update({"pools": [p for p in m["pools"] if p["id"] != "spirit"]}))))
    results.append(case("player pools not shared across morphs", "player_stats.json: True was expected",
                        lambda d: edit(d / "player_stats.json", lambda m: m.update({"shared_across_morphs": False}))))
    results.append(case("variant that sets its own sprite set", "inherits sprite_set",
                        lambda d: add_variant(d, sprite_set="/x/y")))
    def skill_with_ability(d, ability):
        sk = json.loads((d / "skills" / "human.basic.json").read_text()) if (d / "skills" / "human.basic.json").exists() else None
        return sk
    def human_skill_ability(d, ability):
        form = json.loads((d / "forms" / "human.json").read_text())
        sid = form["skills"][0]
        f = next(p for p in (d / "skills").glob("*.json") if json.loads(p.read_text())["id"] == sid)
        edit(f, lambda m: m.update({"ability": ability}))
    results.append(case("humanoid skill that bites", "form's tags do not allow",
                        lambda d: human_skill_ability(d, "bite")))
    results.append(case("skill with an unknown ability", "form's tags do not allow",
                        lambda d: human_skill_ability(d, "teleport")))
    results.append(case("ability with an unknown animation", "unknown animation",
                        lambda d: edit(d / "body_type_abilities.json", lambda m: m["abilities"][0].update({"animation": "moonwalk"}))))
    results.append(case("body type allows an unknown ability", "allows unknown ability",
                        lambda d: edit(d / "body_type_abilities.json", lambda m: m["body_types"][0]["allowed"].append("laser_eyes"))))
    results.append(case("extra tag that needs approval, not approved", "needs approval by Ziyue Li",
                        lambda d: edit(d / "forms" / "human.json", lambda m: m.update({"extra_tags": [{"tag": "jaws", "approved_by": "Claude"}]}))))
    results.append(case("extra tag that does not exist", "extra tag laser is unknown",
                        lambda d: edit(d / "forms" / "human.json", lambda m: m.update({"extra_tags": [{"tag": "laser"}]}))))
    results.append(case("ability requiring an unknown tag", "requires unknown tag",
                        lambda d: edit(d / "body_type_abilities.json", lambda m: m["abilities"][0].update({"requires_all": ["magic_hands"]}))))
    results.append(case("allowed list that does not match the tags", "does not match its tags",
                        lambda d: edit(d / "body_type_abilities.json", lambda m: m["body_types"][0]["tags"].remove("hands"))))
    results.append(case("missing core animation in a body type", "required_animations must include all core",
                        lambda d: edit(d / "bases" / "beast.json", lambda m: m["required_animations"].remove("hit"))))
    results.append(case("ability not allowed or denied", "must either allow or deny",
                        lambda d: edit(d / "body_type_abilities.json", lambda m: m["body_types"][0]["denied"].pop())))
    results.append(case("body type allows and denies the same ability", "both allows and denies",
                        lambda d: edit(d / "body_type_abilities.json", lambda m: m["body_types"][0]["denied"][0]["abilities"].append(m["body_types"][0]["allowed"][0]))))
    results.append(case("specific animation without body types", "must list body_types",
                        lambda d: edit(d / "animations.json", lambda m: next(a for a in m["animations"] if a["scope"] == "specific").pop("body_types"))))
    results.append(case("allowed ability whose animation is not made for the body type", "is not made for that body type",
                        lambda d: edit(d / "animations.json", lambda m: next(a for a in m["animations"] if a["id"] == "kick")["body_types"].remove("base.humanoid"))))
    results.append(case("morph rule with a value outside its options", "which is not one of",
                        lambda d: edit(d / "morph_ability_rules.json", lambda m: m["on_morph"].update({"skill_cooldowns": "free_refresh"}))))
    results.append(case("option names an unknown target", "unknown target",
                        lambda d: edit(d / "battle_options.json", lambda m: m["options"][0]["allowed_targets"].append("moon"))))
    results.append(case("option that skips the cooldown", "True was expected",
                        lambda d: edit(d / "battle_options.json", lambda m: m["options"][0].update({"respects_cooldown": False}))))
    bad = results.count(False)
    print(f"{len(results) - bad} passed, {bad} failed")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
