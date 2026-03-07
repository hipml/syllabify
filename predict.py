import sys
from pathlib import Path

import torch

from model import SyllableTransformer, tokenize

DEFAULT_CHECKPOINT = Path("checkpoints/best.pt")


def load_model(checkpoint: Path = DEFAULT_CHECKPOINT) -> SyllableTransformer:
    if not checkpoint.exists():
        print(f"Error: no checkpoint at {checkpoint}", file=sys.stderr)
        print("Run: python data/prepare.py && python train.py", file=sys.stderr)
        sys.exit(1)
    ckpt = torch.load(checkpoint, map_location="cpu", weights_only=False)
    model = SyllableTransformer(**ckpt["config"])
    model.load_state_dict(ckpt["model_state_dict"])
    model.eval()
    return model


@torch.no_grad()
def predict(model: SyllableTransformer, word: str) -> int:
    tokens = torch.tensor(tokenize(word)).unsqueeze(0)
    logits = model(tokens)
    return int(logits.argmax(1).item()) + 1


def main() -> None:
    import argparse

    parser = argparse.ArgumentParser(description="Count syllables in English words")
    parser.add_argument("words", nargs="*", help="Words to count (stdin if omitted)")
    parser.add_argument("--checkpoint", type=Path, default=DEFAULT_CHECKPOINT)
    args = parser.parse_args()

    model = load_model(args.checkpoint)

    words = args.words or [line.strip() for line in sys.stdin if line.strip()]
    for word in words:
        print(f"{word}\t{predict(model, word)}")


if __name__ == "__main__":
    main()
