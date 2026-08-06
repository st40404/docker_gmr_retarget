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

**Unitree G1（預設）：**

```bash
gmr-retarget --bvh_file /root/work/data/lafan1/walk1_subject1.bvh --override
```

**Ti5 T170：**

```bash
gmr-retarget --robot ti5_t170 \
  --bvh_file /root/work/data/lafan1/walk1_subject1.bvh --override
```

**整包 LAFAN1 → G1 CSV：**

```bash
gmr-retarget
# 等同
/root/work/src/docker/retarget_lafan1.sh
```

**單檔說明：** `--bvh_file` 只處理／覆寫**那一條** motion。資料夾裡若還看到其他檔（例如先前的 `walk1_subject1`），是舊產物，不會被這次命令重算；要清掉請手動 `rm`。

**主機一鍵（不進互動 Shell）：**

```bash
./run.sh retarget --bvh_file /root/work/data/lafan1/walk1_subject1.bvh
./run.sh retarget --robot ti5_t170 --bvh_file /root/work/data/lafan1/walk3_subject4.bvh --override
./run.sh retarget   # 整包（預設 G1）
```

輸出：

* G1 PKL：`src/motions/pkl/unitree_g1/*.pkl`；CSV：`src/motions/g1/*.csv`
* Ti5 PKL：`src/motions/pkl/ti5_t170/*.pkl`；CSV：`src/motions/ti5_t170/*.csv`（39 欄 = 3+4+32）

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

### Unitree G1 模型來源（已切到 robot_description）

`unitree_g1` 預設使用：

`src/robot_description/unitree_g1_description/xml/g1_29dof.xml`

（GMR 走 MuJoCo MJCF，不是 raw URDF。）

切回 GMR 內建 mocap XML：

```bash
GMR_G1_MODEL=builtin gmr-retarget --bvh_file ...
```

或指定任意 XML：

```bash
GMR_G1_XML=/path/to/model.xml gmr-retarget --bvh_file ...
```

輸出會進 `motions/pkl/my_robot/` 與 `motions/my_robot/*.csv`。

目前 BeyondMimic G1 任務相容的是 **`unitree_g1`（29 DoF）**；不要用 `unitree_g1_with_hands`（43 DoF）。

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

* `bvh_to_robot_dataset.py` 的 FK：若 GPU 架構不被目前 PyTorch 支援（例如 RTX 50 系列 sm_120），會自動改用 CPU；有相容 CUDA 時仍優先用 GPU。
* LAFAN1 授權為 CC BY-NC-ND，使用請遵守原始授權。
* 離開容器後若仍佔名，可：`docker stop gmr-retarget`
* 單獨 `docker exec` 不會走 entrypoint，需手動：`/root/work/src/docker/setup_gmr.sh`

---

## 本專案新增／修改功能（相對上游）

以下為本工作區相對於官方 GMR / 一般流程的客製內容，方便之後維護與交接。

### 1. Retarget 專用 Docker（`src/docker/`）

- 輕量映像 `gmr-retarget`（CUDA + PyTorch cu128 + MuJoCo / mink），**不含** Isaac Sim / BeyondMimic。
- 使用方式對齊 `isaac_sim_ws`：`./build.sh`、`./run.sh`、entrypoint 自動 `setup_gmr.sh`。
- 掛載整個 `src/`，並把本機 LAFAN1 BVH 掛到容器 `/root/work/data/lafan1`。
- 便捷指令：
  - `gmr-verify`：檢查 Python / torch / mujoco / GMR import
  - `gmr-retarget`：一鍵 BVH → PKL → CSV
  - `gmr-setup`：重新 `pip install -e GMR`

### 2. 一鍵腳本 `retarget_lafan1.sh`

管線：

```text
LAFAN1 .bvh → GMR retarget → .pkl → .csv（BeyondMimic 格式）
```

- 預設機器人：`unitree_g1`（可用 `--robot` 或 `RETARGET_ROBOT` 覆寫）。
- **單檔模式**（`--bvh_file`）只轉換該條 motion 的 CSV，不會掃整個 PKL 資料夾。
- **批次模式**會處理整個 BVH 目錄。
- PKL 已存在時預設跳過；加 `--override` 才重算。
- CSV **只輸出到** `motions/g1/`（`unitree_g1`）或 `motions/<robot>/`；不再保留 `pkl/.../csv` 重複副本。
- 主機也可：`./run.sh retarget --bvh_file ...`

### 3. G1 模型改走 `robot_description`（`GMR/.../params.py`）

- `unitree_g1` 預設載入：

  `src/robot_description/unitree_g1_description/xml/g1_29dof.xml`

  （MuJoCo MJCF；非 raw URDF。）
- 環境變數切換：
  - `GMR_G1_MODEL=robot_description`（預設）
  - `GMR_G1_MODEL=builtin` → 改回 GMR 內建 `g1_mocap_29dof.xml`
  - `GMR_G1_XML=/path/to/model.xml` → 指定任意模型

### 4. 上游 GMR 腳本修正（`GMR/scripts/bvh_to_robot_dataset.py`）

- 匯入改為 `load_bvh_file`（舊名 `load_lafan1_file` 已不存在）。
- `src_human` 改為 `bvh_lafan1`（對應 `ik_configs/bvh_lafan1_to_g1.json`）。
- FK 裝置：偵測 GPU 架構；不支援時自動 fallback 到 CPU（避免 RTX 5060 + 舊 PyTorch wheel 報 `no kernel image`）。

### 5. 目錄約定

```text
src/
├── docker/                          # 本 Docker 與腳本
├── GMR/                             # 上游 GMR（含上述小修）
├── robot_description/               # 自有／公司機器人模型（含 G1）
├── ubisoft-laforge-animation-dataset-master/lafan1/lafan1/  # 原生 BVH
└── motions/
    ├── pkl/<robot>/*.pkl            # GMR 中間產物
    └── g1/*.csv                     # 給 BeyondMimic 的最終 CSV
```

### 6. 接到 BeyondMimic

產出的 CSV 為 36 欄（root xyz + quat xyzw + 29 DoF）、30 FPS，可直接在 Isaac / BeyondMimic 環境執行：

```bash
./isaaclab.sh -p .../csv_to_npz.py \
  --input_file .../motions/g1/<name>.csv \
  --input_fps 30 \
  --output_name <name>_gmr \
  --output_fps 50 \
  --headless
```

再以 `replay_npz.py` 驗證後，用 `Tracking-Flat-G1-v0` 訓練。

### 7. Ti5 T170 接入 GMR（`ti5_t170`）

已把 `robot_description` 的 Ti5 T170（**無靈巧手、t_pose**）接到 GMR，路徑與 G1 平行。GMR 目前只註冊無手 t_pose。

**模型／設定：**

| 項目 | 路徑 |
|------|------|
| URDF | `robot_description/ti5_t170_description/usd/T170-V2.1-A0_t_pose.urdf` |
| MJCF（GMR 預設） | `robot_description/ti5_t170_description/xml/T170-V2.1-A0_t_pose.xml` |
| URDF→MJCF 轉換腳本 | `convert2mjcf/scripts/urdf_to_mjcf.py`（通用；輸入任意 URDF） |
| IK config | `GMR/general_motion_retargeting/ik_configs/bvh_lafan1_to_ti5_t170.json` |
| robot 名稱 | `ti5_t170`（`params.py` 已註冊） |
| root body | `BASE_S` |

重新產生 MJCF：

```bash
# 容器內
python /root/work/src/convert2mjcf/scripts/urdf_to_mjcf.py \
  --urdf /root/work/src/robot_description/ti5_t170_description/usd/T170-V2.1-A0_t_pose.urdf \
  --out  /root/work/src/robot_description/ti5_t170_description/xml/T170-V2.1-A0_t_pose.xml \
  --root_link BASE_S
```

可選：`--mesh_dir`、省略 `--out`（預設寫到 `<pkg>/xml/<urdf名>_mocap.xml`）、`--no-floor`。
過大的 STL 會自動 decimate 並寫成 `*_mocap.STL`。

**Retarget（BVH → CSV）：**

```bash
gmr-retarget --robot ti5_t170 \
  --bvh_file /root/work/data/lafan1/walk1_subject1.bvh --override
```

輸出：
- PKL：`motions/pkl/ti5_t170/*.pkl`
- CSV：`motions/ti5_t170/*.csv`

**CSV 格式（與 G1 不同）：**

- 欄數：**39** = root xyz(3) + quat xyzw(4) + **32** DoF（無靈巧手）
- FPS：30
- DoF 順序（`qpos[7:]` / actuator 順序）：

```text
L_HIP_P, L_HIP_R, L_HIP_Y, L_KNEE_P, L_ANKLE_P, L_ANKLE_R,
R_HIP_P, R_HIP_R, R_HIP_Y, R_KNEE_P, R_ANKLE_P, R_ANKLE_R,
WAIST_Y, WAIST_R, WAIST_P,
L_SHOULDER_P, L_SHOULDER_R, L_SHOULDER_Y, L_ELBOW_Y, L_WRIST_P, L_WRIST_Y, L_WRIST_R,
R_SHOULDER_P, R_SHOULDER_R, R_SHOULDER_Y, R_ELBOW_Y, R_WRIST_P, R_WRIST_Y, R_WRIST_R,
NECK_Y, NECK_P, NECK_R
```

**注意：**

- GMR `ti5_t170` 綁定**無手 t_pose** MJCF；q_pose／靈巧手尚未另註冊。
- **不能**直接丟進 BeyondMimic `Tracking-Flat-G1-v0`（那是 G1 29-DoF）。
- IK 權重／quat offset 初版沿用 G1 結構對到 Ti5 body；品質需再以 `bvh_to_robot.py` 可視化微調。
- 頸部目前未在 IK table 追蹤（維持預設角）。
