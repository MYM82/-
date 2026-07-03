# 基于区块链的众筹系统

## 项目简介
基于以太坊的去中心化众筹平台，使用 Solidity + Hardhat + ethers.js 实现。

## 功能
- 项目创建、资金捐赠、项目展示
- 筹款成功：发起人提取资金
- 筹款失败：捐赠者退款
- 早期捐赠者标记（前10位）
- 里程碑阶段性资金释放

## 环境
- Node.js v22.14.0
- Hardhat ^2.19.0
- ethers.js 6.7.0
- MetaMask

## 启动步骤

```bash
# 1. 启动本地测试链
npx hardhat node

# 2. 部署合约
npx hardhat run scripts/deploy.js --network localhost

# 3. 将合约地址填入 src/index.html 的 CONTRACT_ADDRESS

# 4. 启动前端
npx lite-server --baseDir src
```

## 目录结构
- contracts/ — 智能合约
- scripts/ — 部署脚本
- src/ — 前端页面
