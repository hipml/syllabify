# syllabify

Neural network that counts syllables. Transformer trained on CMU Pronouncing Dictionary.

## setup

```
git clone git@github.com:hipml/syllabify.git
cd syllabify
uv sync
```

## usage

```bash
# 1. Download data
uv run python data/prepare.py

# 2. Train (~1 min on GPU)
uv run python train.py

# 3. Predict
uv run python predict.py haiku beautiful silence

```
