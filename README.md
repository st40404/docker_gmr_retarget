# GMR Retarget Docker

此環境對齊 `isaac_sim_ws/src/docker` 的使用方式（`build.sh` / `run.sh` / entrypoint 自動 setup），
但**只做一件事**：把 LAFAN1 原生 `.bvh` 透過 [GMR](https://github.com/YanjieZe/GMR) retarget 成
BeyondMimic 可用的機器人 `.csv`（預設 Unitree G1；之後可換成自己的機器人）。

> 不含 Isaac Sim / Isaac Lab / BeyondMimic 訓練。NPZ 與 RL 訓練請繼續用 `isaac_sim_ws`。

## 環境建議

* NVIDIA driver + [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html)
* Docker
* 主機已有：
  * `src/GMR`（已 clone）
  * LAFAN1 BVH（`src/ubisoft-laforge-animation-dataset-master/lafan1/lafan1`）

## 目錄佈局（主機）

```text
retarget_ws/src/
├── docker/                 # 本資料夾
├── GMR/                    # YanjieZe/GMR（掛載進容器）
├── robot_description/      # 之後自有機器人模型可放這裡
├── ubisoft-laforge-animation-dataset-master/
│   └── lafan1/lafan1/      # 原生 .bvh（77 條）
└── motions/
    ├── pkl/<robot>/        # GMR 中間產物 .pkl（只有 pkl，沒有 csv）
    └── g1/*.csv            # 最終給 BeyondMimic 的 CSV（unitree_g1 → g1/）
```

容器內對應：

| 容器路徑 | 說明 |
|---------|------|
| `/root/work/src` | 整個 `retarget_ws/src` |
| `/root/work/data/lafan1` | 主機 LAFAN1 BVH（唯讀掛載） |
| `/root/work/src/motions` | retarget 輸出 |

## 快速開始

### Step 1：編譯映像

```bash
cd /home/ron/retarget_ws/src/docker
./build.sh
```

映像名稱預設：`gmr-retarget`（基於 `nvidia/cuda:12.4.1-runtime-ubuntu22.04` + PyTorch cu128 + MuJoCo / mink）。
RTX 50 系列（Blackwell / sm_120）需 cu128；若映像仍是舊的 cu124，請重新 `./build.sh`。

### Step 2：啟動容器

```bash
# 雙面板 Terminator
./run.sh

# 或只要 Shell
./run.sh bash
```

`entrypoint` 會自動呼叫 `setup_gmr.sh`（冪等：`pip install -e /root/work/src/GMR`）。

略過自動安裝：

```bash
SKIP_GMR_SETUP=1 ./run.sh bash
```

若主機 LAFAN1 路徑不同：

```bash
LAFAN1_HOST_DIR=/path/to/lafan1/bvh ./run.sh bash
```

預設掛載（與 `src` 同層的本機資料集）：

`src/ubisoft-laforge-animation-dataset-master/lafan1/lafan1`

### Step 3：驗證

容器內：

```bash
gmr-verify
# 或跑單檔實際 retarget：
RUN_ONE=1 gmr-verify
```

### Step 4：Retarget（BVH → PKL → CSV）

**整包 LAFAN1 → G1 CSV：**

```bash
gmr-retarget
# 等同
/root/work/src/docker/retarget_lafan1.sh
```

**單檔：**

```bash
gmr-retarget --bvh_file /root/work/data/lafan1/walk1_subject1.bvh
```

**主機一鍵（不進互動 Shell）：**

```bash
./run.sh retarget --bvh_file /root/work/data/lafan1/walk1_subject1.bvh
./run.sh retarget   # 整包
```

輸出：

* PKL：`src/motions/pkl/unitree_g1/*.pkl`
* CSV：`src/motions/g1/*.csv`（`unitree_g1` 自動對齊 BeyondMimic 慣用目錄名；其他 robot 則為 `motions/<robot>/`）

### Step 5：接到 BeyondMimic

把 CSV 拷到 / 掛到 Isaac 工作區後：

```bash
# 在 isaac_sim_ws Docker / Isaac Lab 內
./isaaclab.sh -p .../csv_to_npz.py \
  --input_file /path/to/walk1_subject1.csv \
  --input_fps 30 \
  --output_name walk1_subject1_gmr \
  --output_fps 50 \
  --headless
```

CSV 約定：`root_pos(3) + root_rot_xyzw(4) + dof(29) = 36` 欄，30 FPS。

## 之後換成自己的機器人

1. 在 GMR 加入機器人（MuJoCo XML / URDF + `ik_configs`），並註冊一個 `--robot` 名稱  
   （參考 GMR `DOC.md` 與 `general_motion_retargeting/ik_configs/`）。
2. 自有模型可放在 `src/robot_description/`（已 clone）。
3. 執行時改 robot 名稱即可：

```bash
RETARGET_ROBOT=my_robot ./run.sh retarget
# 或容器內
gmr-retarget --robot my_robot
```

輸出會進 `motions/pkl/my_robot/` 與 `motions/my_robot/*.csv`。

目前 GMR 內建、且 BeyondMimic G1 任務相容的是 **`unitree_g1`（29 DoF）**；不要用 `unitree_g1_with_hands`（43 DoF）。

## 常用指令對照

| 目的 | 指令 |
|------|------|
| 建映像 | `./build.sh` |
| 開 Terminator | `./run.sh` |
| 進 Shell | `./run.sh bash` |
| 批次 retarget | `./run.sh retarget` |
| 容器內重裝 GMR | `gmr-setup --force-pip` |
| 單檔可視化（需 X11） | 見下方 |

### 單檔可視化（MuJoCo 視窗）

主機：

```bash
xhost +local:docker
MUJOCO_GL=glfw ./run.sh bash
```

容器內：

```bash
cd /root/work/src/GMR
python scripts/bvh_to_robot.py \
  --bvh_file /root/work/data/lafan1/walk1_subject1.bvh \
  --robot unitree_g1 \
  --format lafan1 \
  --save_path /root/work/src/motions/pkl/unitree_g1/walk1_subject1.pkl
```

批次腳本 `bvh_to_robot_dataset.py` **不開視窗**，適合量產。

## 手動呼叫 GMR 原生命令

```bash
cd /root/work/src/GMR

# BVH → PKL（無頭）
python scripts/bvh_to_robot_dataset.py \
  --src_folder /root/work/data/lafan1 \
  --tgt_folder /root/work/src/motions/pkl/unitree_g1 \
  --robot unitree_g1

# PKL → CSV
python scripts/batch_gmr_pkl_to_csv.py \
  --folder /root/work/src/motions/pkl/unitree_g1
# CSV 在 .../pkl/unitree_g1/csv/
```

## 注意事項

* `bvh_to_robot_dataset.py` 的 FK 預設用 `cuda:0`，請確保 `./run.sh` 有 `--gpus all`。
* LAFAN1 授權為 CC BY-NC-ND，使用請遵守原始授權。
* 離開容器後若仍佔名，可：`docker stop gmr-retarget`
* 單獨 `docker exec` 不會走 entrypoint，需手動：`/root/work/src/docker/setup_gmr.sh`
