"""Add auxiliary codes from data/aux_code.csv to the pinyin of a Rime dictionary.

Appends the auxiliary code of each character to its pinyin syllable. Entries
whose character count differs from their syllable count are replaced with a
warning comment.

Usage::

    python3 scripts/add_dict_aux_code.py <dict_path> --schema <schema> --output <output_path>
"""

import argparse
import csv
import unicodedata
from contextlib import ExitStack
from dataclasses import dataclass
from pathlib import Path

AUX_CODE_PATH = Path(__file__).resolve().parent.parent / "data" / "aux_code.csv"


@dataclass
class DictEntry:
    text: str
    pinyins: list[str]
    weight: str
    stem: str

    @property
    def pronounced_characters(self) -> list[str]:
        """Return the characters that each take one pinyin syllable."""
        return [
            char
            for char in self.text
            if not char.isspace() and unicodedata.category(char)[0] not in "PS"
        ]


def load_aux_code_maps() -> dict[str, dict[str, str]]:
    """Return the character-to-code map of each schema, keyed by schema name."""
    with AUX_CODE_PATH.open("r", encoding="utf-8", newline="") as input_file:
        reader = csv.DictReader(input_file)
        assert reader.fieldnames
        aux_code_maps: dict[str, dict[str, str]] = {
            schema: {} for schema in reader.fieldnames[1:]
        }
        for row in reader:
            char = row["#"]
            for schema, aux_code_map in aux_code_maps.items():
                aux_code_map[char] = row[schema]

    return aux_code_maps


def add_dict_aux_code(dict_path: Path, outputs: dict[Path, dict[str, str]]) -> None:
    """Read the dictionary once and write one output per aux-code map."""
    with ExitStack() as stack:
        input_file = stack.enter_context(dict_path.open("r", encoding="utf-8"))
        output_files = {
            stack.enter_context(output_path.open("w", encoding="utf-8")): aux_code_map
            for output_path, aux_code_map in outputs.items()
        }

        in_header = True
        for line in input_file:
            raw = line.rstrip("\n")

            if in_header:
                in_header = "..." not in line
                for output_file in output_files:
                    output_file.write(line)
                continue

            if not raw or raw.lstrip().startswith("#") or "\t" not in raw:
                for output_file in output_files:
                    output_file.write(line)
                continue

            entry = parse_dict_entry(raw)
            if len(entry.pronounced_characters) != len(entry.pinyins):
                warning = f"# Warning: pinyin count does not match character count in {dict_path}: {raw}"
                print(warning)
                for output_file in output_files:
                    output_file.write(warning + "\n")
                continue

            for output_file, aux_code_map in output_files.items():
                output_file.write(format_dict_entry(entry, aux_code_map) + "\n")


def parse_dict_entry(line: str) -> DictEntry:
    """Parse a tab-separated entry, treating a numeric second column as the weight."""
    columns = line.split("\t")
    text = columns[0]
    code = columns[1]
    weight = columns[2] if len(columns) > 2 else ""
    stem = columns[3] if len(columns) > 3 else ""

    if code.isdecimal():
        weight, code = code, ""

    return DictEntry(
        text=text,
        pinyins=code.split(" ") if code else [],
        weight=weight,
        stem=stem,
    )


def format_dict_entry(entry: DictEntry, aux_code_map: dict[str, str]) -> str:
    """Format the entry with the auxiliary code appended to each pinyin syllable."""
    code = " ".join(
        f"{pinyin};{aux_code_map.get(char, '')}"
        for pinyin, char in zip(entry.pinyins, entry.pronounced_characters)
    )
    columns = [entry.text, code]
    if entry.stem:
        columns += [entry.weight, entry.stem]
    elif entry.weight:
        columns.append(entry.weight)
    return "\t".join(columns)


def parse_args(schemas: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("dict_path", type=Path, help="Input dictionary file.")
    parser.add_argument(
        "-s",
        "--schema",
        required=True,
        choices=schemas,
        help="Auxiliary code schema to add.",
    )
    parser.add_argument(
        "-o",
        "--output",
        required=True,
        type=Path,
        help="Output dictionary file.",
    )
    return parser.parse_args()


def main() -> None:
    aux_code_maps = load_aux_code_maps()
    args = parse_args(list(aux_code_maps))
    add_dict_aux_code(args.dict_path, {args.output: aux_code_maps[args.schema]})


if __name__ == "__main__":
    main()
