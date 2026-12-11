# ML-Fight
2D combat game based on player behavioural prediction using neural networks.

If you don't want to view the source code or deal with Godot, download the game from [here](https://cptprice7.itch.io/ml-fight). Otherwise, download and install [Godot](https://godotengine.org/), and import this folder into it.

This version has the enemy AI based on my behaviour and playstyle. By default, both the Godot project and exported builds keep using my built-in weights (`default_model_weights.json`) even after training. If you wish to train and switch to your own playstyle, do the following:
1. Run the game (exported build or in Godot), press **ESC** to pause the game, and click **`TOGGLE ML LOGGING`** to turn it **ON**.
2. Play the game until at least 25,000 lines (datapoints) are saved to `combat_data.txt`, which takes about 20-30 minutes.
3. Run `train.py` inside the game folder as explained below (if using the itch.io download, `train.py` is included in the game folder alongside the executable). This generates `model_weights.json` without overwriting `default_model_weights.json`.
4. Open the pause menu and click **`AI WEIGHTS: DEFAULT`** to switch it to **`AI WEIGHTS: CUSTOM`** (your newly trained `model_weights.json`).

### Restoring Default Weights & Resetting Data
- **Switch back in-game:** Press **ESC** and click **`AI WEIGHTS: CUSTOM`** to switch back to **`AI WEIGHTS: DEFAULT`** at any time.
- **Delete custom weights completely:** Delete `model_weights.json` from the game folder. The original weights remain safely backed up in `default_model_weights.json` (and packed inside exported builds).
- **Clear training data:** Click **`RESET ML DATA`** (or delete `combat_data.txt`) or toggle logging in the pause menu at any time without affecting your weights.

### Running train.py

Using [uv](https://docs.astral.sh/uv/) (recommended):
```
# Inside the cloned repository:
uv run train.py

# Standalone (e.g. inside an exported itch.io game folder without pyproject.toml):
uv run --with numpy --with pandas train.py
```

Using standard Python:
Install `numpy` and `pandas`, then run:
```
python train.py
```

If you have an Nvidia graphics card, CUDA Toolkit (version 13), and CuPy installed, `train.py` will automatically use the GPU. Otherwise, it runs on CPU. You can force CPU mode by passing `--cpu`:
```
python train.py --cpu
```
