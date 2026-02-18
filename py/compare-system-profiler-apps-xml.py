import argparse
from lxml import etree
import sys

# python3 ~/scripts/py/compare-system-profiler-apps-xml.py -ub /Users/super/Downloads/a.xml /Users/super/Downloads/sys_details.xml

def parse_xml(file):
    try:
        tree = etree.parse(file)
        items = tree.xpath('//key[text()="_items"]/following-sibling::array[1]/dict')
        return {item.xpath('string(key[text()="path"]/following-sibling::string[1])') for item in items}
    except Exception as e:
        print(f"Error parsing {file}: {e}")
        return set()


def compare_xml(file1, file2):
    paths1 = parse_xml(file1)
    paths2 = parse_xml(file2)

    unique_to_file1 = paths1 - paths2
    unique_to_file2 = paths2 - paths1

    return unique_to_file1, unique_to_file2


def main():
    parser = argparse.ArgumentParser(description="Compare XML files for unique application paths.")
    parser.add_argument("file1", help="Path to the first XML file")
    parser.add_argument("file2", help="Path to the second XML file")
    parser.add_argument("-ua", action="store_true", help="Print paths unique to file1")
    parser.add_argument("-ub", action="store_true", help="Print paths unique to file2")

    args = parser.parse_args()

    if not args.ua and not args.ub:
        parser.print_usage()
        sys.exit(1)

    unique1, unique2 = compare_xml(args.file1, args.file2)

    dupe1 = []
    dupe2 = []
    for path in unique1:
        parts = path.split('/')
        for path2 in unique2:
            parts2 = path2.split('/')
            if (parts2[len(parts2) - 1] == parts[len(parts) - 1]):
                dupe1.append(path)
                dupe2.append(path2)
                print(f"dupe (differing path) {path}, {path2}")
    unique1 = unique1 - set(dupe1)
    unique2 = unique2 - set(dupe2)

    if args.ua:
        print("Unique paths to file1:")
        for path in unique1: print(f"- {path}")

    if args.ub:
        print("\nUnique paths to file2:")
        for path in unique2: print(f"- {path}")


if __name__ == "__main__":
    main()
