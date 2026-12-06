# RidePulse iOS 原生專案 (v2.1.0 - 動態島與背景語音/GPS 強化版)

本專案為 RidePulse 的 iOS 原生應用（支援 iOS 16.2+），針對 iPhone 騎士提供：
1. **動態島（Dynamic Island）與鎖屏即時動態（Live Activities）**：切換至 Google Maps 導航或鎖屏時，自動顯示目前通話狀態（`🎙️ 通話` / `🔇 靜音` / `📻 PTT` / `📡 定位`）與 **`> 10 km/h` 即時彩色時速**。
2. **原生背景語音保活與藍牙耳機控制**：整合 `AVAudioSession`（`.playAndRecord` + 藍牙安全帽耳機路由）與 `MPRemoteCommandCenter`（鎖屏與耳機播放鍵一鍵切換靜音）。
3. **原生背景持續 GPS 定位**：整合 `CLLocationManager`（`allowsBackgroundLocationUpdates = true`），鎖屏或背景導航時持續回傳座標給全隊並即時刷新動態島時速。

---

## ☁️ 使用雲端 macOS 產出 `RidePulse.ipa`（兩種方式擇一）

### 方式 A：在 Windows 一鍵自動上傳 GitHub 並下載 `.ipa`（最省事）
1. 前往 GitHub 建立一組 Token（勾選 `repo` 與 `workflow`）：
   https://github.com/settings/tokens/new?scopes=repo,workflow&description=RidePulse-IPA-Builder
2. 在 PowerShell 執行：
   ```powershell
   powershell -ExecutionPolicy Bypass -File "C:\Users\Shiuan\Desktop\RidePulse-iOS\cloud-build-ipa.ps1"
   ```
3. 貼上 Token 後，腳本會自動建立儲存庫、啟動 GitHub 雲端 `macos-15` (Xcode 16) 編譯，約 **2~4 分鐘**自動把編譯好的 `RidePulse.ipa` 下載回：
   - `C:\Users\Shiuan\Desktop\RidePulse-iOS\RidePulse.ipa`
   - `C:\Users\Shiuan\Desktop\teammate-map\public\RidePulse.ipa`（同步放入網頁登入頁供直接下載！）

### 方式 B：透過網頁手動上傳至 GitHub
1. 在 GitHub 建立一個新倉庫，將本資料夾所有檔案（包含隱藏的 `.github/workflows/build-ipa.yml`）上傳。
2. 點擊上方 **Actions** 分頁 → 選擇 **Build RidePulse iOS IPA** → 點擊 **Run workflow**。
3. 編譯完成後下載 `RidePulse-iOS-IPA` 壓縮檔，解壓出 `RidePulse.ipa` 放入 `C:\Users\Shiuan\Desktop\teammate-map\public\RidePulse.ipa` 即可。
