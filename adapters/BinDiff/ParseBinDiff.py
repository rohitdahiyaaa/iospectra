# Copyright 2026 Rohit Dahiya
# SPDX-License-Identifier: Apache-2.0

import json
import sqlite3
import sys
from pathlib import Path


def encode_address(value):
    if value is None:
        return None
    return "0x{:x}".format(int(value))


def create_fixture(database_path, sql_path):
    connection = sqlite3.connect(database_path)
    try:
        connection.executescript(Path(sql_path).read_text(encoding="utf-8"))
        connection.commit()
    finally:
        connection.close()


def parse_database(database_path):
    uri = Path(database_path).resolve().as_uri() + "?mode=ro"
    connection = sqlite3.connect(uri, uri=True)
    connection.row_factory = sqlite3.Row
    try:
        tables = {row[0] for row in connection.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        required = {"metadata", "file", "function", "functionalgorithm"}
        missing = sorted(required - tables)
        if missing:
            raise ValueError("BinDiff database is missing required tables: " + ", ".join(missing))
        metadata_row = connection.execute("SELECT version,file1,file2,description,created,modified,similarity,confidence FROM metadata LIMIT 1").fetchone()
        if metadata_row is None:
            raise ValueError("BinDiff database has no metadata row")
        metadata = dict(metadata_row)
        files = {row["id"]: dict(row) for row in connection.execute("SELECT id,filename,exefilename,hash,functions,libfunctions,calls,basicblocks,libbasicblocks,edges,libedges,instructions,libinstructions FROM file")}
        if metadata["file1"] not in files or metadata["file2"] not in files:
            raise ValueError("BinDiff metadata references a missing input file")
        rows = connection.execute('SELECT f.id,f.address1,f.name1,f.address2,f.name2,f.similarity,f.confidence,f.flags,f.algorithm,a.name AS algorithm_name,f.evaluate,f.commentsported,f.basicblocks,f.edges,f.instructions FROM "function" AS f LEFT JOIN functionalgorithm AS a ON a.id=f.algorithm ORDER BY f.id').fetchall()
        functions = []
        matched = []
        changed = []
        added = []
        removed = []
        unmatched = []
        for row in rows:
            item = dict(row)
            item["BaselineAddress"] = encode_address(item.pop("address1"))
            item["BaselineName"] = item.pop("name1")
            item["TargetAddress"] = encode_address(item.pop("address2"))
            item["TargetName"] = item.pop("name2")
            item["Similarity"] = item.pop("similarity")
            item["Confidence"] = item.pop("confidence")
            item["Algorithm"] = item.pop("algorithm_name")
            item.pop("algorithm", None)
            functions.append(item)
            has_baseline = item["BaselineAddress"] is not None
            has_target = item["TargetAddress"] is not None
            if has_baseline and has_target:
                item["Status"] = "changed" if item["Similarity"] is not None and item["Similarity"] < 1.0 else "matched"
                matched.append(item)
                if item["Status"] == "changed":
                    changed.append(item)
            elif has_target:
                item["Status"] = "added"
                added.append(item)
                unmatched.append(item)
            elif has_baseline:
                item["Status"] = "removed"
                removed.append(item)
                unmatched.append(item)
            else:
                item["Status"] = "unresolved"
                unmatched.append(item)
        return {
            "SchemaVersion": 1,
            "DatabasePath": str(Path(database_path).resolve()),
            "BinDiffVersion": metadata["version"],
            "Metadata": metadata,
            "BaselineFile": files[metadata["file1"]],
            "TargetFile": files[metadata["file2"]],
            "FunctionCount": len(functions),
            "MatchedFunctionCount": len(matched),
            "ChangedFunctionCount": len(changed),
            "AddedFunctionCount": len(added),
            "RemovedFunctionCount": len(removed),
            "Functions": functions,
            "Matches": matched,
            "ChangedFunctions": changed,
            "AddedFunctions": added,
            "RemovedFunctions": removed,
            "UnmatchedFunctions": unmatched,
            "ConfidenceSource": "BinDiff SQLite function.confidence column; values are preserved verbatim",
            "SimilaritySource": "BinDiff SQLite function.similarity column; values are preserved verbatim",
            "Status": "completed"
        }
    finally:
        connection.close()


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "--create-fixture":
        create_fixture(sys.argv[2], sys.argv[3])
        return
    if len(sys.argv) != 2:
        raise ValueError("usage: ParseBinDiff.py <result.BinDiff>")
    print(json.dumps(parse_database(sys.argv[1]), ensure_ascii=False, separators=(",", ":")))


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        print(json.dumps({"Status": "failed", "Error": str(error)}), file=sys.stderr)
        sys.exit(2)
