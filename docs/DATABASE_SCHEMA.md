# SQLite 数据与迁移

阶段 06 实施，保存范围按 [ADR 003](adr/003-games.md) 评审。以下为逻辑表设计。运行中的房间和会话以内存为准，浏览器重连直接读取当前权威状态。

## 表与约束

| 表 | 主键与关键列 | 约束 |
|---|---|---|
| game_catalog | game_id、game_version 联合主键，enabled、metadata_json | 每个版本单独校验，引用旧局时保留版本 |
| game_content | content_id、content_version 联合主键，game_id、game_version、payload_json、license | 引用目录版本。导入时校验格式、重复项与来源 |
| app_settings | key 主键，value_json、updated_at | 仅保存白名单设置，不存登录或管理信息 |
| room_history | room_id 主键，host_mode、created_at、closed_at | 创建时模式仅作初始记录，未关房时 closed_at 可空 |
| game_history | match_id 主键，room_id、game_id、game_version、host_mode、started_at、ended_at、result_json | 引用房间与目录版本。按局保存实际模式和最小结算摘要 |
| room_snapshots | room_id、state_version 联合主键，match_id、game_id、game_version、schema_version、created_at、snapshot_json | 只保存确有恢复用途的字段，关房清除 |

ID 和 JSON 用 TEXT，时间和状态版本用 INTEGER，布尔值限 0、1。按房间及结束时间索引历史。默认不创建玩家画像表，不保存真实身份、会话令牌、加入链接、隐藏词或其他玩家的私密视图。

## 写入、清除与恢复

1. 保存结算时同一事务写入房间引用与对局摘要，match_id 重复不得重复计分。存储失败要提示历史未保存，不能回滚已通知玩家的胜负。
2. 内容导入先完整解析到临时区。验证版本、类型、条目上限、必填字段与许可证后事务提交。失败时报告错误项并保留旧内容。进行中的对局继续使用原版本。
3. 备份只包含设置、授权内容和允许导出的历史。导入前校验格式和版本。提供清除历史入口，删除关联摘要与已结束房间记录，不影响活跃房间。
4. 启动时读数据库版本，迁移前先备份。逐版本执行事务，校验外键和记录数后提交版本。失败回滚，保留原库。高于当前支持版本时停止写入并提示升级。
5. 测试覆盖空库、上一版数据、重复迁移、中途失败、损坏导入、磁盘写入失败和历史清除。快照不承诺进程强退后无损续局。
