"""Generate Pro dictionaries from normalized auxiliary-code data."""

import shutil
from pathlib import Path

from add_dict_aux_code import add_dict_aux_code, load_aux_code_maps

DICTS_DIR = Path("dicts")
DIST_DIR = Path("dist")
IGNORED_DICTS = ["english.dict.yaml", "reverse.dict.yaml"]


def generate_pro_dicts(
    dicts_dir: Path, dist_dir: Path, ignored_dicts: list[str]
) -> None:
    aux_code_maps = load_aux_code_maps()
    print(f"已加载辅助码方案: {', '.join(aux_code_maps)}")

    for dict_file in dicts_dir.iterdir():
        if not dict_file.is_file() or not dict_file.name.endswith(".dict.yaml"):
            continue

        outputs = {
            dist_dir / f"rime-wanxiang-{schema}-fuzhu" / dict_file: aux_code_map
            for schema, aux_code_map in aux_code_maps.items()
        }
        for out_file in outputs:
            out_file.parent.mkdir(parents=True, exist_ok=True)

        if dict_file.name in ignored_dicts:
            print(f"\n==> 复制 {dict_file.name}")
            copy_dict(dict_file, list(outputs))
        else:
            print(f"\n==> 处理 {dict_file.name}")
            add_dict_aux_code(dict_file, outputs)
            for out_file in outputs:
                print(f"已处理: {out_file}")


def copy_dict(dict_file: Path, out_files: list[Path]) -> None:
    """Copy the dictionary file directly to the output directories."""
    for out_file in out_files:
        shutil.copy2(dict_file, out_file)
        print(f"已复制: {out_file}")


def main() -> None:
    generate_pro_dicts(
        dicts_dir=DICTS_DIR,
        dist_dir=DIST_DIR,
        ignored_dicts=IGNORED_DICTS,
    )


if __name__ == "__main__":
    main()
