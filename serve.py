import sys
import re
from pathlib import Path

import torch

from model import SyllableTransformer, tokenize

WORD_RE = re.compile(r"[a-z']+")


def load_model():
    ckpt_path = Path(__file__).parent / "checkpoints" / "best.pt"
    if not ckpt_path.exists():
        sys.stderr.write(f"syllabify: no checkpoint at {ckpt_path}\n")
        sys.exit(1)
    ckpt = torch.load(ckpt_path, map_location="cpu", weights_only=False)
    model = SyllableTransformer(**ckpt["config"])
    model.load_state_dict(ckpt["model_state_dict"])
    model.eval()
    return model


@torch.no_grad()
def count_line(model, line):
    words = WORD_RE.findall(line.lower())
    if not words:
        return 0
    total = 0
    for word in words:
        tokens = torch.tensor(tokenize(word)).unsqueeze(0)
        total += int(model(tokens).argmax(1).item()) + 1
    return total


def main():
    model = load_model()
    sys.stdout.write("ready\n")
    sys.stdout.flush()

    lines = []
    for raw in sys.stdin:
        line = raw.rstrip("\n")
        if line == "<<<END>>>":
            for text in lines:
                sys.stdout.write(f"{count_line(model, text)}\n")
            sys.stdout.write("<<<END>>>\n")
            sys.stdout.flush()
            lines = []
        else:
            lines.append(line)


if __name__ == "__main__":
    main()
