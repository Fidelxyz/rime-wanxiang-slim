---
outline: deep
---

# 自定义词库

## 用户短语

从 `custom` 文件夹下复制 `custom_phrase.txt`（或创建空白文本文件）到 [Rime **用户目录**](https://github.com/rime/home/wiki/UserData)后，可在该文件中添加用户短语。

一行代表一个用户短语，格式为：`词汇<Tab>编码<Tab>权重`，以制表符分隔。权重为可选项。

### 特殊字符转义

`custom_phrase.txt` 支持以下转义字符：

| 转义字符 | 解析结果 |
| --- | --- |
| `\n` | 换行 |
| `\s` | 空格 |
| `\t` | 制表符 |
| `\\` | 反斜杠 |

### 配置

```yaml
custom_phrase:
  dictionary: ""
  user_dict: custom_phrase
  db_class: stabledb
  enable_completion: false
  enable_sentence: false
  initial_quality: 99
```

::: tip 使用其他用户短语文件

如需改用其他用户短语文件，可在方案自定义文件 `custom.yaml` 中添加以下补丁：

```yaml
patch:
  custom_phrase/user_dict: user_custom_phrase
```

以上配置会将用户短语文件改为用户目录下的 `user_custom_phrase.txt`。

:::

## 自定义主词库

为避免更新时修改被覆盖，不建议直接修改方案的词库文件，而是创建新的自定义词库文件，通过以下其中一种方式添加用户词库。

::: warning

若[使用交互式安装器更新方案](/getting-started/installation#通过交互式安装器安装)，需注意：

- 自定义词库文件**不能**放入方案原有的子文件夹（如 `dicts`）中；
- 自定义词库文件放在用户目录根目录下时，文件名**不能**以 `wanxiang_` 开头。

否则，自定义词库文件会被更新程序覆盖。

:::

### 方法一：追加新词库

该方法适用于**仅追加新词库**的情形。

在 **[Rime 用户目录](https://github.com/rime/home/wiki/UserData)根目录**下新建词库文件 `your_user_dict.dict.yaml`，并在方案自定义文件 `custom.yaml` 中 `translator/packs` 项下引入新的词典：

```yaml
patch:
  translator/packs/+:
    - your_user_dict
```

追加的自定义词库文件须满足以下要求：

- 词库文件位于**用户目录根目录**下，且头部的 **`name` 字段**须与文件名（不含 `.dict.yaml`）一致。子文件夹中的词库可由根目录下的自定义词库文件通过 `import_tables` 引入，再将该文件追加到 `translator/packs`。
- 词库编码仅由**方案词库中已有的音节**组成。含有其他音节的词条会在部署时被丢弃，此时请改用方法二。

### 方法二：修改方案引用词库

该方法适用于需要**修改方案词库**的情形。

1. 复制方案词库文件 `wanxiang.dict.yaml` 到原文件旁，并重命名为任意名称。下文以 `your_user_dict.dict.yaml` 为例。

2. 修改 `your_user_dict.dict.yaml` 中的 `import_tables` 词库引用。

3. 在方案自定义文件 `custom.yaml` 中添加补丁：

   ```yaml
   patch:
     translator/dictionary: your_user_dict
     user_dict/dictionary: your_user_dict
     candidate_pinner/dictionary: your_user_dict
     user_dict_appender/dictionary: your_user_dict
   ```

### 扩展词库数据

可前往上游 [rime-wanxiang-data](https://github.com/amzxyz/rime-wanxiang-data/releases/tag/dict-nightly) 仓库获取扩展词库，通过上述方式按需开启。

::: tip 扩展词库推荐

[rime-genshin-dict](https://github.com/Fidelxyz/rime-genshin-dict)：原神词库

:::

### 为词库添加辅助码 <Badge type="tip" text="仅 Pro" />

进阶版（Pro）的词库需携带辅助码。若自定义词库编码仅含拼音，可使用本仓库的脚本 `scripts/add_dict_aux_code.py` 添加辅助码。

1. 克隆本仓库。

   ```shell
   git clone https://github.com/Fidelxyz/rime-wanxiang-slim.git --depth 1
   cd rime-wanxiang-slim
   ```

2. 运行脚本。

   ```shell
   python3 scripts/add_dict_aux_code.py your_user_dict.dict.yaml -s flypy -o your_user_dict_flypy.dict.yaml
   ```

   使用 `-s` 或 `--schema` 指定辅助码方案，`-o` 或 `--output` 指定输出词库文件。
