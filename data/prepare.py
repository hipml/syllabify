import re
import random
import urllib.request
from collections import Counter
from pathlib import Path

CMUDICT_URL = (
    "https://raw.githubusercontent.com/cmusphinx/cmudict/master/cmudict.dict"
)
DATA_DIR = Path(__file__).parent
TRAIN_FILE = DATA_DIR / "train.txt"
VAL_FILE = DATA_DIR / "val.txt"

# ARPAbet vowel nuclei end with a stress digit
VOWEL_RE = re.compile(r"^[AEIOU][A-Z]*[012]$")


def count_syllables(phonemes: list[str]) -> int:
    return sum(1 for p in phonemes if VOWEL_RE.match(p))


def main() -> None:
    print("Downloading CMU Pronouncing Dictionary...")
    req = urllib.request.Request(CMUDICT_URL, headers={"User-Agent": "syllables/0.1"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        lines = resp.read().decode("latin-1").splitlines()

    print(f"Parsing {len(lines):,} lines...")
    entries: list[tuple[str, int]] = []

    for line in lines:
        line = line.strip()
        if not line or line.startswith(";;;"):
            continue
        parts = line.split()
        word, phonemes = parts[0], parts[1:]

        # Skip alternate pronunciations: WORD(1), WORD(2), ...
        if "(" in word:
            continue

        word_clean = word.lower()
        # Only keep words made of letters, hyphens, apostrophes
        if not re.fullmatch(r"[a-z'-]+", word_clean):
            continue

        syllables = count_syllables(phonemes)
        if syllables < 1:
            continue

        entries.append((word_clean, min(syllables, 10)))  # cap at 10

    print(f"Loaded {len(entries):,} words.")
    dist = Counter(s for _, s in entries)
    print("Syllable distribution:")
    for k in sorted(dist):
        print(f"  {k:2d}: {dist[k]:6,}")

    random.seed(42)
    random.shuffle(entries)
    split = int(0.9 * len(entries))
    train, val = entries[:split], entries[split:]

    DATA_DIR.mkdir(parents=True, exist_ok=True)
    TRAIN_FILE.write_text("\n".join(f"{w}\t{s}" for w, s in train) + "\n")
    VAL_FILE.write_text("\n".join(f"{w}\t{s}" for w, s in val) + "\n")
    print(f"\nSaved {len(train):,} train  /  {len(val):,} val")
    print(f"  {TRAIN_FILE}")
    print(f"  {VAL_FILE}")


if __name__ == "__main__":
    main()
