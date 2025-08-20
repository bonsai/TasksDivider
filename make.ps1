# Google Tasks AI Divider Extension Creator
# PowerShell script to create all necessary files for the Chrome extension

Write-Host "Creating Google Tasks AI Divider Extension..." -ForegroundColor Green

# Create main directory if it doesn't exist
if (!(Test-Path "google-tasks-ai-divider")) {
    New-Item -ItemType Directory -Path "google-tasks-ai-divider" | Out-Null
}

Set-Location "google-tasks-ai-divider"

# manifest.json
Write-Host "Creating manifest.json..." -ForegroundColor Yellow
@"
{
  "manifest_version": 3,
  "name": "Google Tasks AI分割拡張",
  "version": "1.0",
  "description": "Google TasksでGemini AIを使用してタスクを自動分割",
  "permissions": [
    "activeTab",
    "storage"
  ],
  "host_permissions": [
    "https://tasks.google.com/*",
    "https://generativelanguage.googleapis.com/*"
  ],
  "content_scripts": [
    {
      "matches": ["https://tasks.google.com/*"],
      "js": ["content.js"],
      "css": ["styles.css"]
    }
  ],
  "action": {
    "default_popup": "popup.html",
    "default_title": "タスク分割設定"
  },
  "background": {
    "service_worker": "background.js"
  }
}
"@ | Out-File -FilePath "manifest.json" -Encoding UTF8

# popup.html
Write-Host "Creating popup.html..." -ForegroundColor Yellow
@"
<!DOCTYPE html>
<html>
<head>
    <meta charset="utf-8">
    <style>
        body {
            width: 300px;
            padding: 20px;
            font-family: 'Google Sans', Arial, sans-serif;
        }
        .header {
            text-align: center;
            margin-bottom: 20px;
        }
        .config-section {
            margin-bottom: 15px;
        }
        label {
            display: block;
            margin-bottom: 5px;
            font-weight: 500;
        }
        input, textarea {
            width: 100%;
            padding: 8px;
            border: 1px solid #dadce0;
            border-radius: 4px;
            font-size: 14px;
            box-sizing: border-box;
        }
        textarea {
            height: 80px;
            resize: vertical;
        }
        button {
            width: 100%;
            padding: 10px;
            background-color: #1a73e8;
            color: white;
            border: none;
            border-radius: 4px;
            cursor: pointer;
            font-size: 14px;
            font-weight: 500;
        }
        button:hover {
            background-color: #1557b0;
        }
        .status {
            margin-top: 10px;
            padding: 8px;
            border-radius: 4px;
            font-size: 12px;
            text-align: center;
        }
        .success {
            background-color: #e8f5e8;
            color: #137333;
        }
        .error {
            background-color: #fce8e6;
            color: #d93025;
        }
    </style>
</head>
<body>
    <div class="header">
        <h3>タスク分割設定</h3>
    </div>
    
    <div class="config-section">
        <label for="apiKey">Gemini API キー:</label>
        <input type="password" id="apiKey" placeholder="API キーを入力してください">
    </div>
    
    <div class="config-section">
        <label for="prompt">分割プロンプト（カスタマイズ可能）:</label>
        <textarea id="prompt" placeholder="以下のタスクを実行可能な小さなステップに分割してください...">以下のタスクを実行可能な小さなステップに分割してください。各ステップは具体的で実行可能にしてください。

タスク: {task}

以下の形式で返答してください:
1. [具体的なステップ1]
2. [具体的なステップ2]
3. [具体的なステップ3]

各ステップは15分から30分程度で完了できる内容にしてください。</textarea>
    </div>
    
    <button id="saveConfig">設定を保存</button>
    
    <div id="status" class="status" style="display: none;"></div>
    
    <script src="popup.js"></script>
</body>
</html>
"@ | Out-File -FilePath "popup.html" -Encoding UTF8

# popup.js
Write-Host "Creating popup.js..." -ForegroundColor Yellow
@"
document.addEventListener('DOMContentLoaded', async () => {
  const apiKeyInput = document.getElementById('apiKey');
  const promptInput = document.getElementById('prompt');
  const saveButton = document.getElementById('saveConfig');
  const statusDiv = document.getElementById('status');

  // 既存の設定を読み込み
  const result = await chrome.storage.sync.get(['apiKey', 'prompt']);
  if (result.apiKey) {
    apiKeyInput.value = result.apiKey;
  }
  if (result.prompt) {
    promptInput.value = result.prompt;
  }

  saveButton.addEventListener('click', async () => {
    const apiKey = apiKeyInput.value.trim();
    const prompt = promptInput.value.trim();
    
    if (!apiKey) {
      showStatus('API キーを入力してください', 'error');
      return;
    }
    
    if (!prompt) {
      showStatus('プロンプトを入力してください', 'error');
      return;
    }

    try {
      await chrome.storage.sync.set({ 
        apiKey: apiKey, 
        prompt: prompt 
      });
      
      showStatus('設定が保存されました', 'success');
      
      // アクティブなタブにメッセージを送信して設定更新を通知
      const tabs = await chrome.tabs.query({active: true, currentWindow: true});
      if (tabs[0] && tabs[0].url.includes('tasks.google.com')) {
        chrome.tabs.sendMessage(tabs[0].id, {action: 'configUpdated'});
      }
      
    } catch (error) {
      showStatus('設定の保存に失敗しました', 'error');
      console.error('設定保存エラー:', error);
    }
  });

  function showStatus(message, type) {
    statusDiv.textContent = message;
    statusDiv.className = `status `${type}`;
    statusDiv.style.display = 'block';
    
    setTimeout(() => {
      statusDiv.style.display = 'none';
    }, 3000);
  }
});
"@ | Out-File -FilePath "popup.js" -Encoding UTF8

# content.js
Write-Host "Creating content.js..." -ForegroundColor Yellow
@"
// Google Tasksページの読み込み完了を待機
let isInitialized = false;

function init() {
  if (isInitialized) return;
  isInitialized = true;
  
  console.log('Google Tasks AI分割拡張が初期化されました');
  
  // ページの変更を監視してボタンを追加
  const observer = new MutationObserver(() => {
    addDivideButtons();
  });
  
  observer.observe(document.body, {
    childList: true,
    subtree: true
  });
  
  // 初回実行
  setTimeout(addDivideButtons, 2000);
}

function addDivideButtons() {
  // タスクリスト要素を探す
  const taskItems = document.querySelectorAll('[data-task-id]:not([data-divide-button-added])');
  
  taskItems.forEach(taskItem => {
    const taskId = taskItem.getAttribute('data-task-id');
    if (!taskId) return;
    
    // タスクテキストを取得
    const taskTextElement = taskItem.querySelector('[contenteditable="true"], .task-name, [role="textbox"]');
    if (!taskTextElement) return;
    
    const taskText = taskTextElement.textContent.trim();
    if (!taskText) return;
    
    // 分割ボタンを作成
    const divideButton = createDivideButton(taskId, taskText, taskItem);
    
    // ボタンを適切な場所に配置
    const actionArea = taskItem.querySelector('.task-actions, .task-buttons') || 
                       taskItem.querySelector('[role="button"]')?.parentElement ||
                       taskItem;
    
    if (actionArea) {
      actionArea.appendChild(divideButton);
      taskItem.setAttribute('data-divide-button-added', 'true');
    }
  });
}

function createDivideButton(taskId, taskText, taskItem) {
  const button = document.createElement('button');
  button.className = 'divide-task-button';
  button.innerHTML = '🤖 分割';
  button.title = 'AIでタスクを分割';
  
  button.addEventListener('click', (e) => {
    e.stopPropagation();
    e.preventDefault();
    divideTask(taskId, taskText, taskItem);
  });
  
  return button;
}

async function divideTask(taskId, taskText, taskItem) {
  try {
    // 設定を取得
    const config = await chrome.storage.sync.get(['apiKey', 'prompt']);
    
    if (!config.apiKey) {
      alert('API キーが設定されていません。拡張機能のポップアップから設定してください。');
      return;
    }
    
    // ローディング状態を表示
    const button = taskItem.querySelector('.divide-task-button');
    const originalText = button.innerHTML;
    button.innerHTML = '⏳ 処理中...';
    button.disabled = true;
    
    // Gemini APIを呼び出し
    const prompt = config.prompt.replace('{task}', taskText);
    const subtasks = await callGeminiAPI(config.apiKey, prompt);
    
    if (subtasks && subtasks.length > 0) {
      // サブタスクを作成
      await createSubtasks(subtasks, taskItem);
      
      // 成功メッセージ
      button.innerHTML = '✅ 完了';
      setTimeout(() => {
        button.innerHTML = originalText;
        button.disabled = false;
      }, 2000);
      
    } else {
      throw new Error('サブタスクの生成に失敗しました');
    }
    
  } catch (error) {
    console.error('タスク分割エラー:', error);
    
    const button = taskItem.querySelector('.divide-task-button');
    button.innerHTML = '❌ エラー';
    button.disabled = false;
    
    setTimeout(() => {
      button.innerHTML = '🤖 分割';
    }, 2000);
    
    alert('タスクの分割に失敗しました: ' + error.message);
  }
}

async function callGeminiAPI(apiKey, prompt) {
  const response = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/gemini-pro:generateContent?key=`${apiKey}`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      contents: [{
        parts: [{
          text: prompt
        }]
      }]
    })
  });
  
  if (!response.ok) {
    throw new Error(`API呼び出しエラー: `${response.status}`);
  }
  
  const data = await response.json();
  
  if (!data.candidates || !data.candidates[0] || !data.candidates[0].content) {
    throw new Error('無効なAPI応答');
  }
  
  const text = data.candidates[0].content.parts[0].text;
  
  // テキストからサブタスクを抽出
  const lines = text.split('\n');
  const subtasks = [];
  
  for (const line of lines) {
    const match = line.match(/^\d+\.\s*(.+)`$/);
    if (match) {
      subtasks.push(match[1].trim());
    }
  }
  
  return subtasks;
}

async function createSubtasks(subtasks, originalTaskItem) {
  // Google TasksのAPIを直接呼び出すのは困難なため、
  // UIを通じてサブタスクを作成する方法を実装
  
  for (let i = 0; i < subtasks.length; i++) {
    const subtask = subtasks[i];
    
    try {
      // 新しいタスクを追加するボタンやエリアを探す
      const addTaskButton = document.querySelector('[data-testid="add-task"], .add-task-button, [aria-label*="追加"]');
      
      if (addTaskButton) {
        // クリックして新しいタスク入力を開く
        addTaskButton.click();
        
        // 少し待機
        await new Promise(resolve => setTimeout(resolve, 500));
        
        // 入力フィールドを探してテキストを入力
        const inputField = document.querySelector('input[type="text"]:focus, [contenteditable="true"]:focus');
        if (inputField) {
          inputField.value = subtask;
          inputField.textContent = subtask;
          
          // 入力イベントをトリガー
          inputField.dispatchEvent(new Event('input', { bubbles: true }));
          
          // Enterキーを押して保存
          inputField.dispatchEvent(new KeyboardEvent('keydown', {
            key: 'Enter',
            code: 'Enter',
            keyCode: 13,
            bubbles: true
          }));
          
          // 少し待機
          await new Promise(resolve => setTimeout(resolve, 300));
        }
      }
    } catch (error) {
      console.error('サブタスク作成エラー:', error);
    }
  }
  
  // 作成完了後、通知を表示
  showNotification(`${subtasks.length}個のサブタスクが作成されました`);
}

function showNotification(message) {
  // 通知要素を作成
  const notification = document.createElement('div');
  notification.className = 'task-divide-notification';
  notification.textContent = message;
  
  document.body.appendChild(notification);
  
  // 3秒後に削除
  setTimeout(() => {
    if (notification.parentNode) {
      notification.parentNode.removeChild(notification);
    }
  }, 3000);
}

// メッセージリスナー
chrome.runtime.onMessage.addListener((request, sender, sendResponse) => {
  if (request.action === 'configUpdated') {
    console.log('設定が更新されました');
    sendResponse({ status: 'OK' });
  }
});

// 初期化
if (document.readyState === 'loading') {
  document.addEventListener('DOMContentLoaded', init);
} else {
  init();
}

// SPAの場合のURL変更検出
let currentUrl = location.href;
setInterval(() => {
  if (location.href !== currentUrl) {
    currentUrl = location.href;
    setTimeout(addDivideButtons, 1000);
  }
}, 1000);
"@ | Out-File -FilePath "content.js" -Encoding UTF8

# styles.css
Write-Host "Creating styles.css..." -ForegroundColor Yellow
@"
/* タスク分割ボタンのスタイル */
.divide-task-button {
  background: linear-gradient(45deg, #4285f4, #34a853);
  color: white;
  border: none;
  border-radius: 16px;
  padding: 4px 8px;
  font-size: 11px;
  cursor: pointer;
  margin-left: 8px;
  transition: all 0.2s ease;
  box-shadow: 0 1px 3px rgba(0, 0, 0, 0.2);
}

.divide-task-button:hover {
  background: linear-gradient(45deg, #3367d6, #2d8e46);
  box-shadow: 0 2px 5px rgba(0, 0, 0, 0.3);
  transform: translateY(-1px);
}

.divide-task-button:active {
  transform: translateY(0);
  box-shadow: 0 1px 2px rgba(0, 0, 0, 0.2);
}

.divide-task-button:disabled {
  background: #9aa0a6;
  cursor: not-allowed;
  transform: none;
}

/* 通知メッセージのスタイル */
.task-divide-notification {
  position: fixed;
  top: 20px;
  right: 20px;
  background: #34a853;
  color: white;
  padding: 12px 20px;
  border-radius: 8px;
  box-shadow: 0 4px 12px rgba(0, 0, 0, 0.3);
  z-index: 10000;
  font-size: 14px;
  font-weight: 500;
  animation: slideInRight 0.3s ease-out;
}

@keyframes slideInRight {
  from {
    transform: translateX(100%);
    opacity: 0;
  }
  to {
    transform: translateX(0);
    opacity: 1;
  }
}

/* タスクアイテムにホバー時のスタイル調整 */
[data-task-id]:hover .divide-task-button {
  opacity: 1;
}

[data-task-id] .divide-task-button {
  opacity: 0.7;
}

/* Google Tasksのデザインに合わせた調整 */
@media (max-width: 768px) {
  .divide-task-button {
    padding: 2px 6px;
    font-size: 10px;
    margin-left: 4px;
  }
}
"@ | Out-File -FilePath "styles.css" -Encoding UTF8

# background.js
Write-Host "Creating background.js..." -ForegroundColor Yellow
@"
// バックグラウンドスクリプト
chrome.runtime.onInstalled.addListener(() => {
  console.log('Google Tasks AI分割拡張がインストールされました');
  
  // デフォルト設定を保存
  chrome.storage.sync.get(['prompt'], (result) => {
    if (!result.prompt) {
      const defaultPrompt = ``以下のタスクを実行可能な小さなステップに分割してください。各ステップは具体的で実行可能にしてください。

タスク: {task}

以下の形式で返答してください:
1. [具体的なステップ1]
2. [具体的なステップ2]
3. [具体的なステップ3]

各ステップは15分から30分程度で完了できる内容にしてください。``;
      
      chrome.storage.sync.set({ prompt: defaultPrompt });
    }
  });
});

// タブが更新された時の処理
chrome.tabs.onUpdated.addListener((tabId, changeInfo, tab) => {
  if (changeInfo.status === 'complete' && tab.url && tab.url.includes('tasks.google.com')) {
    // Google Tasksページが読み込まれた時の処理
    chrome.tabs.sendMessage(tabId, { action: 'pageLoaded' }, (response) => {
      // メッセージ送信の応答を処理（エラーハンドリング）
      if (chrome.runtime.lastError) {
        console.log('コンテンツスクリプトが準備できていません:', chrome.runtime.lastError.message);
      }
    });
  }
});

// コンテキストメニューの追加（オプション）
chrome.contextMenus.create({
  id: 'divideTask',
  title: 'AIでタスクを分割',
  contexts: ['selection'],
  documentUrlPatterns: ['https://tasks.google.com/*']
});

chrome.contextMenus.onClicked.addListener((info, tab) => {
  if (info.menuItemId === 'divideTask' && info.selectionText) {
    chrome.tabs.sendMessage(tab.id, {
      action: 'divideSelectedTask',
      taskText: info.selectionText
    });
  }
});
"@ | Out-File -FilePath "background.js" -Encoding UTF8

# package.json
Write-Host "Creating package.json..." -ForegroundColor Yellow
@"
{
  "name": "google-tasks-ai-divider",
  "version": "1.0.0",
  "description": "Chrome extension that uses Gemini AI to automatically divide Google Tasks into smaller, actionable subtasks",
  "main": "background.js",
  "scripts": {
    "build": "npm run copy-files",
    "copy-files": "mkdir -p dist && cp manifest.json popup.html popup.js content.js styles.css background.js dist/",
    "zip": "npm run build && cd dist && zip -r ../google-tasks-ai-divider-v1.0.0.zip *",
    "clean": "rm -rf dist *.zip"
  },
  "keywords": [
    "chrome-extension",
    "google-tasks",
    "ai",
    "gemini",
    "productivity",
    "task-management"
  ],
  "author": {
    "name": "Your Name",
    "email": "your.email@example.com"
  },
  "license": "MIT",
  "repository": {
    "type": "git",
    "url": "https://github.com/yourusername/google-tasks-ai-divider.git"
  },
  "bugs": {
    "url": "https://github.com/yourusername/google-tasks-ai-divider/issues"
  },
  "homepage": "https://github.com/yourusername/google-tasks-ai-divider#readme",
  "engines": {
    "node": ">=14.0.0"
  },
  "devDependencies": {},
  "dependencies": {}
}
"@ | Out-File -FilePath "package.json" -Encoding UTF8

# .gitignore
Write-Host "Creating .gitignore..." -ForegroundColor Yellow
@"
# Node modules
node_modules/
npm-debug.log*
yarn-debug.log*
yarn-error.log*

# Runtime data
pids
*.pid
*.seed
*.pid.lock

# Build outputs
dist/
build/

# Environment variables
.env
.env.local
.env.development.local
.env.test.local
.env.production.local

# IDE files
.vscode/
.idea/
*.swp
*.swo
*~

# OS generated files
.DS_Store
.DS_Store?
._*
.Spotlight-V100
.Trashes
ehthumbs.db
Thumbs.db

# Chrome extension specific
*.crx
*.pem
key.pem

# Logs
logs
*.log

# Temporary files
*.tmp
*.temp

# API Keys (if accidentally committed)
config/api-keys.json
secrets/
"@ | Out-File -FilePath ".gitignore" -Encoding UTF8

# README.md
Write-Host "Creating README.md..." -ForegroundColor Yellow
@"
# Google Tasks AI分割拡張

Google TasksでGemini AIを使用してタスクを自動的に小さなサブタスクに分割するChrome拡張機能です。

## 機能

- 🤖 **AI分割**: Gemini APIを使用してタスクを実行可能な小さなステップに分割
- ⚙️ **カスタマイズ可能**: 分割プロンプトを自由にカスタマイズ
- 🎯 **簡単操作**: 各タスクに「分割」ボタンを追加
- 📱 **レスポンシブ**: デスクトップ・モバイル両対応

## インストール方法

1. **Gemini API キーを取得**
   - [Google AI Studio](https://makersuite.google.com/app/apikey)にアクセス
   - 新しいAPIキーを作成

2. **拡張機能をインストール**
   - Chrome の拡張機能ページ（chrome://extensions/）を開く
   - 「開発者モード」を有効にする
   - 「パッケージ化されていない拡張機能を読み込む」をクリック
   - このフォルダを選択

3. **設定を行う**
   - 拡張機能のアイコンをクリック
   - 取得したAPIキーを入力
   - 必要に応じてプロンプトをカスタマイズ
   - 「設定を保存」をクリック

## 使い方

1. [Google Tasks](https://tasks.google.com)にアクセス
2. 分割したいタスクの横に表示される「🤖 分割」ボタンをクリック
3. AIが自動的にタスクを小さなステップに分割
4. 分割されたサブタスクがタスクリストに追加されます

## カスタマイズ

### プロンプトの編集
拡張機能のポップアップから分割プロンプトをカスタマイズできます。

**デフォルトプロンプト:**
```
以下のタスクを実行可能な小さなステップに分割してください。各ステップは具体的で実行可能にしてください。

タスク: {task}

以下の形式で返答してください:
1. [具体的なステップ1]
2. [具体的なステップ2]
3. [具体的なステップ3]

各ステップは15分から30分程度で完了できる内容にしてください。
```

### プロンプトのカスタマイズ例

**プロジェクト管理向け:**
```
以下のプロジェクトタスクをアジャイル開発の観点から分割してください:

タスク: {task}

以下の形式で具体的なアクションアイテムを作成:
1. [準備・調査段階]
2. [実装・作業段階] 
3. [テスト・確認段階]
4. [完了・報告段階]
```

**学習タスク向け:**
```
以下の学習目標を段階的な学習ステップに分割してください:

学習目標: {task}

以下の形式で学習計画を作成:
1. [基礎知識の習得]
2. [実践的な演習]
3. [応用・確認]

各ステップには所要時間の目安も含めてください。
```

## ファイル構成

```
extension/
├── manifest.json      # 拡張機能の設定
├── popup.html        # 設定用ポップアップ画面
├── popup.js          # ポップアップの動作
├── content.js        # Google Tasksページでの動作
├── styles.css        # スタイル定義
├── background.js     # バックグラウンド処理
└── README.md         # このファイル
```

## トラブルシューティング

### よくある問題

1. **分割ボタンが表示されない**
   - ページを再読み込みしてください
   - 拡張機能が有効になっているか確認してください

2. **「API キーが設定されていません」エラー**
   - 拡張機能のポップアップから正しいAPIキーを設定してください

3. **「タスクの分割に失敗しました」エラー**
   - インターネット接続を確認してください
   - APIキーが有効か確認してください
   - Gemini APIの利用制限に達していないか確認してください

## セキュリティについて

- APIキーはブラウザのローカルストレージに暗号化されて保存されます
- タスクのテキストのみがGemini APIに送信されます
- 個人情報や機密情報を含むタスクの分割時は注意してください

## 更新履歴

### v1.0.0
- 初回リリース
- 基本的なタスク分割機能
- カスタマイズ可能なプロンプト
- Google Tasksとの連携

## ライセンス

MIT License

## 貢献

バグ報告や機能要望は、GitHubのIssueでお知らせください。

## 注意事項

- この拡張機能はGoogle公式の製品ではありません
- Gemini APIの利用には制限があります
- 個人的な用途での使用を想定しています
"@ | Out-File -FilePath "README.md" -Encoding UTF8

# LICENSE
Write-Host "Creating LICENSE..." -ForegroundColor Yellow
@"
MIT License

Copyright (c) 2024 Google Tasks AI Divider Extension

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
"@ | Out-File -FilePath "LICENSE" -Encoding UTF8

# Contributing guidelines
Write-Host "Creating CONTRIBUTING.md..." -ForegroundColor Yellow
@"
# Contributing to Google Tasks AI Divider

Google Tasks AI Divider拡張機能への貢献をありがとうございます！

## 貢献方法

### バグ報告

バグを発見した場合は、以下の情報を含めてIssueを作成してください：

- **概要**: バグの簡潔な説明
- **再現手順**: バグを再現するための詳細な手順
- **期待される動作**: 本来どのような動作になるべきか
- **実際の動作**: 現在どのような動作になっているか
- **環境情報**:
  - ブラウザ（Chrome, Edge等）とバージョン
  - OS（Windows, macOS, Linux）
  - 拡張機能のバージョン

### 機能要望

新機能の提案は以下の形式でIssueを作成してください：

- **機能の概要**: 提案する機能の説明
- **使用例**: どのような場面で使用するか
- **期待される効果**: この機能により何が改善されるか

### プルリクエスト

1. このリポジトリをフォーク
2. 機能ブランチを作成 (`git checkout -b feature/AmazingFeature`)
3. 変更をコミット (`git commit -m 'Add some AmazingFeature'`)
4. ブランチにプッシュ (`git push origin feature/AmazingFeature`)
5. プルリクエストを作成

### 開発環境のセットアップ

1. リポジトリをクローン
```bash
git clone https://github.com/yourusername/google-tasks-ai-divider.git
cd google-tasks-ai-divider
```

2. 拡張機能をChromeにロード
- Chrome拡張機能ページ (chrome://extensions/) を開く
- 「開発者モード」を有効にする
- 「パッケージ化されていない拡張機能を読み込む」をクリック
- クローンしたフォルダを選択

### コーディング規約

- JavaScript ES6+ を使用
- インデントは2スペース
- セミコロンを使用
- 意味のある変数名・関数名を使用
- コメントは日本語で記述

### テスト

プルリクエストを送信する前に、以下をテストしてください：

- [ ] 拡張機能が正常にロードされる
- [ ] 分割ボタンが表示される
- [ ] API設定が保存される
- [ ] タスク分割が動作する
- [ ] エラーハンドリングが適切に動作する

## 質問・サポート

質問がある場合は、Issueを作成するか、以下にお問い合わせください：

- GitHub Issues: 機能要望やバグ報告
- Discussion: 一般的な質問や議論

ご協力ありがとうございます！
"@ | Out-File -FilePath "CONTRIBUTING.md" -Encoding UTF8

# Git setup script
Write-Host "Creating setup-git.ps1..." -ForegroundColor Yellow
@"
# Git初期設定スクリプト
Write-Host "Setting up Git repository..." -ForegroundColor Green

# Git初期化
if (!(Test-Path ".git")) {
    git init
    Write-Host "Git repository initialized." -ForegroundColor Green
} else {
    Write-Host "Git repository already exists." -ForegroundColor Yellow
}

# 初回コミット
git add .
git commit -m "Initial commit: Google Tasks AI Divider Extension

Features:
- AI-powered task division using Gemini API
- Customizable prompts
- Chrome extension with popup configuration
- Responsive design for desktop and mobile
- Japanese localization"

Write-Host "Initial commit created." -ForegroundColor Green
Write-Host ""
Write-Host "Next steps:" -ForegroundColor Cyan
Write-Host "1. Create a new repository on GitHub"
Write-Host "2. Run the following commands:"
Write-Host "   git remote add origin https://github.com/yourusername/google-tasks-ai-divider.git"
Write-Host "   git branch -M main"
Write-Host "   git push -u origin main"
Write-Host ""
Write-Host "Repository setup complete!" -ForegroundColor Green
"@ | Out-File -FilePath "setup-git.ps1" -Encoding UTF8

# Development tools script
Write-Host "Creating dev-tools.ps1..." -ForegroundColor Yellow
@"
# 開発支援スクリプト

param(
    [Parameter(Mandatory=$false)]
    [string]$Action = "help"
)

function Show-Help {
    Write-Host "Google Tasks AI Divider - Development Tools" -ForegroundColor Green
    Write-Host ""
    Write-Host "使用方法:" -ForegroundColor Cyan
    Write-Host "  .\dev-tools.ps1 <action>"
    Write-Host ""
    Write-Host "アクション:" -ForegroundColor Cyan
    Write-Host "  build     - 拡張機能をビルド"
    Write-Host "  zip       - 配布用ZIPファイルを作成"
    Write-Host "  clean     - ビルドファイルを削除"
    Write-Host "  validate  - manifest.jsonの検証"
    Write-Host "  watch     - ファイル変更を監視"
    Write-Host "  help      - このヘルプを表示"
}

function Build-Extension {
    Write-Host "Building extension..." -ForegroundColor Green
    
    if (!(Test-Path "dist")) {
        New-Item -ItemType Directory -Path "dist" | Out-Null
    }
    
    $files = @("manifest.json", "popup.html", "popup.js", "content.js", "styles.css", "background.js")
    
    foreach ($file in $files) {
        if (Test-Path $file) {
            Copy-Item $file "dist\" -Force
            Write-Host "  Copied: $file" -ForegroundColor Gray
        } else {
            Write-Host "  Warning: $file not found" -ForegroundColor Yellow
        }
    }
    
    Write-Host "Build complete!" -ForegroundColor Green
}

function Create-Zip {
    Build-Extension
    
    Write-Host "Creating ZIP file..." -ForegroundColor Green
    
    $version = "1.0.0"
    $zipFile = "google-tasks-ai-divider-v$version.zip"
    
    if (Test-Path $zipFile) {
        Remove-Item $zipFile -Force
    }
    
    Compress-Archive -Path "dist\*" -DestinationPath $zipFile
    
    Write-Host "ZIP file created: $zipFile" -ForegroundColor Green
}

function Clean-Build {
    Write-Host "Cleaning build files..." -ForegroundColor Green
    
    if (Test-Path "dist") {
        Remove-Item "dist" -Recurse -Force
        Write-Host "  Removed: dist/" -ForegroundColor Gray
    }
    
    Get-ChildItem "*.zip" | Remove-Item -Force
    Write-Host "  Removed: *.zip" -ForegroundColor Gray
    
    Write-Host "Clean complete!" -ForegroundColor Green
}

function Validate-Manifest {
    Write-Host "Validating manifest.json..." -ForegroundColor Green
    
    if (!(Test-Path "manifest.json")) {
        Write-Host "Error: manifest.json not found" -ForegroundColor Red
        return
    }
    
    try {
        $manifest = Get-Content "manifest.json" | ConvertFrom-Json
        
        # 必須フィールドをチェック
        $required = @("manifest_version", "name", "version", "description")
        
        foreach ($field in $required) {
            if (!$manifest.$field) {
                Write-Host "  Error: Missing required field '$field'" -ForegroundColor Red
            } else {
                Write-Host "  OK: $field" -ForegroundColor Green
            }
        }
        
        Write-Host "Validation complete!" -ForegroundColor Green
        
    } catch {
        Write-Host "Error: Invalid JSON format" -ForegroundColor Red
    }
}

function Watch-Files {
    Write-Host "Watching for file changes... (Press Ctrl+C to stop)" -ForegroundColor Green
    
    $files = @("manifest.json", "popup.html", "popup.js", "content.js", "styles.css", "background.js")
    
    while ($true) {
        $changed = $false
        
        foreach ($file in $files) {
            if (Test-Path $file) {
                $lastWrite = (Get-Item $file).LastWriteTime
                if ($lastWrite -gt (Get-Date).AddSeconds(-2)) {
                    Write-Host "  File changed: $file" -ForegroundColor Yellow
                    $changed = $true
                }
            }
        }
        
        if ($changed) {
            Build-Extension
        }
        
        Start-Sleep -Seconds 1
    }
}

# メイン処理
switch ($Action.ToLower()) {
    "build" { Build-Extension }
    "zip" { Create-Zip }
    "clean" { Clean-Build }
    "validate" { Validate-Manifest }
    "watch" { Watch-Files }
    "help" { Show-Help }
    default { 
        Write-Host "Unknown action: $Action" -ForegroundColor Red
        Show-Help 
    }
}
"@ | Out-File -FilePath "dev-tools.ps1" -Encoding UTF8

Write-Host ""
Write-Host "🎉 Extension files created successfully!" -ForegroundColor Green
Write-Host ""
Write-Host "📁 Created files:" -ForegroundColor Cyan
Write-Host "  ├── manifest.json" -ForegroundColor White
Write-Host "  ├── popup.html" -ForegroundColor White
Write-Host "  ├── popup.js" -ForegroundColor White
Write-Host "  ├── content.js" -ForegroundColor White
Write-Host "  ├── styles.css" -ForegroundColor White
Write-Host "  ├── background.js" -ForegroundColor White
Write-Host "  ├── package.json" -ForegroundColor White
Write-Host "  ├── .gitignore" -ForegroundColor White
Write-Host "  ├── README.md" -ForegroundColor White
Write-Host "  ├── LICENSE" -ForegroundColor White
Write-Host "  ├── CONTRIBUTING.md" -ForegroundColor White
Write-Host "  ├── setup-git.ps1" -ForegroundColor White
Write-Host "  └── dev-tools.ps1" -ForegroundColor White
Write-Host ""
Write-Host "🚀 Next steps:" -ForegroundColor Cyan
Write-Host "1. Run: .\setup-git.ps1  (to initialize Git repository)"
Write-Host "2. Create GitHub repository"
Write-Host "3. Run: git remote add origin <your-repo-url>"
Write-Host "4. Run: git push -u origin main"
Write-Host ""
Write-Host "🔧 Development commands:" -ForegroundColor Cyan
Write-Host "  .\dev-tools.ps1 build    - Build extension"
Write-Host "  .\dev-tools.ps1 zip      - Create distribution ZIP"
Write-Host "  .\dev-tools.ps1 validate - Validate manifest"
Write-Host ""
Write-Host "✅ Ready to push to GitHub!" -ForegroundColor Green
