"""Zero-HTTP Roblox XML place (.rbxlx) builder for Projekt G.O.W.N.O.

Reads default.project.json and all mapped scripts under src/, and generates a
standalone .rbxlx place file directly on disk (no Rojo server, no local HTTP,
no Studio plugins required).
"""
import argparse
import json
import os
from xml.sax.saxutils import escape as xml_escape

EXTS = (".luau", ".lua")

ROBLOX_HEADER = (
    '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
    'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
    'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" '
    'version="4">\n'
    "\t<External>null</External>\n"
    "\t<External>nil</External>\n"
)

STANDARD_EMPTY_SERVICES = (
    "Players",
    "SoundService",
    "StarterGui",
    "StarterPack",
    "ReplicatedFirst",
    "ServerStorage",
    "Chat",
)


class RefGen:
    def __init__(self):
        self.n = 0

    def next(self) -> str:
        self.n += 1
        return f"RBX{self.n:08X}"


def class_and_name(filename: str):
    base = filename
    for ext in EXTS:
        if base.endswith(ext):
            base = base[: -len(ext)]
            break
    else:
        return None, None
    if base.endswith(".server"):
        return "Script", base[: -len(".server")]
    if base.endswith(".client"):
        return "LocalScript", base[: -len(".client")]
    return "ModuleScript", base


def cdata_safe(src: str) -> str:
    src = src.replace("\r\n", "\n").replace("\r", "\n")
    src = "".join(c for c in src if ord(c) >= 32 or c in "\t\n")
    return src.replace("]]>", "]]]]><![CDATA[>")


def clock_to_time_of_day(clock_time: float) -> str:
    total_sec = int(round((float(clock_time) % 24.0) * 3600)) % 86400
    hh, rem = divmod(total_sec, 3600)
    mm, ss = divmod(rem, 60)
    return f"{hh:02d}:{mm:02d}:{ss:02d}"


def ind(level: int) -> str:
    return "\t" * level


def emit_script_item(lines: list[str], refs: RefGen, cls: str, name: str, source: str, level: int) -> int:
    ref = refs.next()
    t = ind(level)
    p = ind(level + 1)
    q = ind(level + 2)
    lines.append(f'{t}<Item class="{cls}" referent="{ref}">\n')
    lines.append(f"{p}<Properties>\n")
    if cls in ("Script", "LocalScript"):
        lines.append(f'{q}<bool name="Disabled">false</bool>\n')
    lines.append(f'{q}<Content name="LinkedSource"><null></null></Content>\n')
    lines.append(f'{q}<string name="Name">{xml_escape(name)}</string>\n')
    lines.append(f'{q}<ProtectedString name="Source"><![CDATA[{cdata_safe(source)}]]></ProtectedString>\n')
    lines.append(f"{p}</Properties>\n")
    lines.append(f"{t}</Item>\n")
    return 1


def emit_dir_children(lines: list[str], refs: RefGen, dir_path: str, level: int) -> int:
    count = 0
    for entry in sorted(os.listdir(dir_path)):
        full = os.path.join(dir_path, entry)
        if os.path.isdir(full):
            ref = refs.next()
            t = ind(level)
            p = ind(level + 1)
            q = ind(level + 2)
            lines.append(f'{t}<Item class="Folder" referent="{ref}">\n')
            lines.append(f"{p}<Properties>\n")
            lines.append(f'{q}<string name="Name">{xml_escape(entry)}</string>\n')
            lines.append(f"{p}</Properties>\n")
            count += emit_dir_children(lines, refs, full, level + 1)
            lines.append(f"{t}</Item>\n")
        else:
            cls, name = class_and_name(entry)
            if cls:
                with open(full, "r", encoding="utf-8") as f:
                    src = f.read()
                count += emit_script_item(lines, refs, cls, name, src, level)
    return count


def node_class_name(key: str, node: dict) -> str:
    if "$className" in node:
        return str(node["$className"])
    if key in ("StarterPlayerScripts", "StarterCharacterScripts"):
        return key
    return "Folder"


def emit_tree_node(lines: list[str], refs: RefGen, repo: str, key: str, node: dict, level: int) -> int:
    count = 0
    if "$path" in node:
        target = os.path.join(repo, node["$path"])
        if os.path.isdir(target):
            ref = refs.next()
            cls = node_class_name(key, node)
            t = ind(level)
            p = ind(level + 1)
            q = ind(level + 2)
            lines.append(f'{t}<Item class="{xml_escape(cls)}" referent="{ref}">\n')
            lines.append(f"{p}<Properties>\n")
            lines.append(f'{q}<string name="Name">{xml_escape(key)}</string>\n')
            lines.append(f"{p}</Properties>\n")
            count += emit_dir_children(lines, refs, target, level + 1)
            lines.append(f"{t}</Item>\n")
        elif os.path.isfile(target):
            cls, _ = class_and_name(os.path.basename(target))
            if cls:
                with open(target, "r", encoding="utf-8") as f:
                    src = f.read()
                count += emit_script_item(lines, refs, cls, key, src, level)
        return count

    ref = refs.next()
    cls = node_class_name(key, node)
    t = ind(level)
    p = ind(level + 1)
    q = ind(level + 2)
    lines.append(f'{t}<Item class="{xml_escape(cls)}" referent="{ref}">\n')
    lines.append(f"{p}<Properties>\n")
    lines.append(f'{q}<string name="Name">{xml_escape(key)}</string>\n')
    lines.append(f"{p}</Properties>\n")
    for child_key, child_node in node.items():
        if child_key.startswith("$") or not isinstance(child_node, dict):
            continue
        count += emit_tree_node(lines, refs, repo, child_key, child_node, level + 1)
    lines.append(f"{t}</Item>\n")
    return count


def emit_service_children(lines: list[str], refs: RefGen, repo: str, node: dict, level: int) -> int:
    count = 0
    for child_key, child_node in node.items():
        if child_key.startswith("$") or not isinstance(child_node, dict):
            continue
        count += emit_tree_node(lines, refs, repo, child_key, child_node, level)
    return count


def emit_workspace(lines: list[str], refs: RefGen, repo: str, node: dict) -> int:
    ws_ref = refs.next()
    cam_ref = refs.next()
    props = node.get("$properties", {}) if isinstance(node, dict) else {}
    fallen_y = props.get("FallenPartsDestroyHeight", -260)

    lines.append(f'\t<Item class="Workspace" referent="{ws_ref}">\n')
    lines.append("\t\t<Properties>\n")
    lines.append(f'\t\t\t<Ref name="CurrentCamera">{cam_ref}</Ref>\n')
    lines.append(f'\t\t\t<float name="FallenPartsDestroyHeight">{fallen_y}</float>\n')
    lines.append('\t\t\t<bool name="FilteringEnabled">true</bool>\n')
    # a file without this property opens with streaming OFF, unlike a new place made in Studio
    streaming = "true" if props.get("StreamingEnabled", True) else "false"
    lines.append(f'\t\t\t<bool name="StreamingEnabled">{streaming}</bool>\n')
    lines.append('\t\t\t<string name="Name">Workspace</string>\n')
    lines.append("\t\t</Properties>\n")
    lines.append(f'\t\t<Item class="Camera" referent="{cam_ref}">\n')
    lines.append("\t\t\t<Properties>\n")
    lines.append('\t\t\t\t<CoordinateFrame name="CFrame">\n')
    lines.append("\t\t\t\t\t<X>0</X><Y>40</Y><Z>60</Z>\n")
    lines.append("\t\t\t\t\t<R00>1</R00><R01>0</R01><R02>0</R02>\n")
    lines.append("\t\t\t\t\t<R10>0</R10><R11>1</R11><R12>0</R12>\n")
    lines.append("\t\t\t\t\t<R20>0</R20><R21>0</R21><R22>1</R22>\n")
    lines.append("\t\t\t\t</CoordinateFrame>\n")
    lines.append('\t\t\t\t<Ref name="CameraSubject">null</Ref>\n')
    lines.append('\t\t\t\t<token name="CameraType">0</token>\n')
    lines.append('\t\t\t\t<float name="FieldOfView">70</float>\n')
    lines.append('\t\t\t\t<string name="Name">Camera</string>\n')
    lines.append("\t\t\t</Properties>\n")
    lines.append("\t\t</Item>\n")
    count = 0
    if isinstance(node, dict):
        count += emit_service_children(lines, refs, repo, node, 2)
    lines.append("\t</Item>\n")
    return count


def emit_starter_player(lines: list[str], refs: RefGen, repo: str, node: dict) -> int:
    sp_ref = refs.next()
    lines.append(f'\t<Item class="StarterPlayer" referent="{sp_ref}">\n')
    lines.append("\t\t<Properties>\n")
    lines.append('\t\t\t<string name="Name">StarterPlayer</string>\n')
    lines.append("\t\t</Properties>\n")

    node = node if isinstance(node, dict) else {}
    has_sps = "StarterPlayerScripts" in node
    has_scs = "StarterCharacterScripts" in node
    count = emit_service_children(lines, refs, repo, node, 2)

    if not has_sps:
        ref = refs.next()
        lines.append(f'\t\t<Item class="StarterPlayerScripts" referent="{ref}">\n')
        lines.append("\t\t\t<Properties>\n")
        lines.append('\t\t\t\t<string name="Name">StarterPlayerScripts</string>\n')
        lines.append("\t\t\t</Properties>\n")
        lines.append("\t\t</Item>\n")
    if not has_scs:
        ref = refs.next()
        lines.append(f'\t\t<Item class="StarterCharacterScripts" referent="{ref}">\n')
        lines.append("\t\t\t<Properties>\n")
        lines.append('\t\t\t\t<string name="Name">StarterCharacterScripts</string>\n')
        lines.append("\t\t\t</Properties>\n")
        lines.append("\t\t</Item>\n")

    lines.append("\t</Item>\n")
    return count


def emit_lighting(lines: list[str], refs: RefGen, repo: str, node: dict) -> int:
    ref = refs.next()
    props = node.get("$properties", {}) if isinstance(node, dict) else {}
    brightness = props.get("Brightness", 2.5)
    clock_time = props.get("ClockTime", 14.5)
    tod = clock_to_time_of_day(clock_time)

    lines.append(f'\t<Item class="Lighting" referent="{ref}">\n')
    lines.append("\t\t<Properties>\n")
    lines.append(f'\t\t\t<float name="Brightness">{brightness}</float>\n')
    lines.append('\t\t\t<string name="Name">Lighting</string>\n')
    lines.append(f'\t\t\t<string name="TimeOfDay">{tod}</string>\n')
    lines.append("\t\t</Properties>\n")
    count = 0
    if isinstance(node, dict):
        count += emit_service_children(lines, refs, repo, node, 2)
    lines.append("\t</Item>\n")
    return count


def emit_generic_service(lines: list[str], refs: RefGen, repo: str, svc_name: str, node: dict | None) -> int:
    ref = refs.next()
    lines.append(f'\t<Item class="{xml_escape(svc_name)}" referent="{ref}">\n')
    lines.append("\t\t<Properties>\n")
    lines.append(f'\t\t\t<string name="Name">{xml_escape(svc_name)}</string>\n')
    lines.append("\t\t</Properties>\n")
    count = 0
    if isinstance(node, dict):
        count += emit_service_children(lines, refs, repo, node, 2)
    lines.append("\t</Item>\n")
    return count


def build_place(repo: str, output_path: str) -> tuple[str, int]:
    project_path = os.path.join(repo, "default.project.json")
    with open(project_path, "r", encoding="utf-8") as f:
        project = json.load(f)

    tree = project.get("tree", {})
    refs = RefGen()
    lines = [ROBLOX_HEADER]
    script_count = 0
    emitted = set()

    script_count += emit_workspace(lines, refs, repo, tree.get("Workspace", {}))
    emitted.add("Workspace")

    for svc in ("ReplicatedStorage", "ServerScriptService"):
        script_count += emit_generic_service(lines, refs, repo, svc, tree.get(svc))
        emitted.add(svc)

    script_count += emit_starter_player(lines, refs, repo, tree.get("StarterPlayer", {}))
    emitted.add("StarterPlayer")

    script_count += emit_lighting(lines, refs, repo, tree.get("Lighting", {}))
    emitted.add("Lighting")

    for svc in STANDARD_EMPTY_SERVICES:
        if svc not in emitted:
            script_count += emit_generic_service(lines, refs, repo, svc, tree.get(svc))
            emitted.add(svc)

    for key, node in tree.items():
        if key.startswith("$") or key in emitted or not isinstance(node, dict):
            continue
        script_count += emit_generic_service(lines, refs, repo, key, node)
        emitted.add(key)

    lines.append("</roblox>\n")

    out_dir = os.path.dirname(os.path.abspath(output_path))
    if out_dir:
        os.makedirs(out_dir, exist_ok=True)
    with open(output_path, "w", encoding="utf-8", newline="\n") as f:
        f.write("".join(lines))

    return output_path, script_count


def main():
    default_repo = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
    parser = argparse.ArgumentParser(description="Build a standalone .rbxlx place file from default.project.json.")
    parser.add_argument("--repo", default=default_repo, help="Path to repo root (containing default.project.json)")
    parser.add_argument("-o", "--output", default=None, help="Output .rbxlx path (default: <repo>/Projekt-G.O.W.N.O.rbxlx)")
    args = parser.parse_args()

    repo = os.path.abspath(args.repo)
    output_path = os.path.abspath(args.output) if args.output else os.path.join(repo, "Projekt-G.O.W.N.O.rbxlx")
    written, count = build_place(repo, output_path)
    print(f"[build_place] Wrote {written} ({count} scripts)")


if __name__ == "__main__":
    main()
