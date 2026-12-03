from pathlib import Path


def main():
    data_dir = Path(__file__).resolve().parent
    row_counts = {}
    for path in sorted(data_dir.glob("../tb/data/weight_layer*.txt")):
        with path.open("rb") as data:
            row_counts[path.name] = sum(1 for line in data if line.strip())

    if not row_counts:
        raise SystemExit(f"No weight_layer*.txt files found in {data_dir}")

    max_rows = max(row_counts.values())
    largest_files = [name for name, rows in row_counts.items() if rows == max_rows]
    print(f"Largest number of rows: {max_rows} (found in {', '.join(largest_files)})")


if __name__ == "__main__":
    main()
