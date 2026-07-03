const hre = require("hardhat");

async function main() {
  console.log("正在部署 Crowdfunding 合约...");
  const Crowdfunding = await hre.ethers.getContractFactory("Crowdfunding");
  const crowdfunding = await Crowdfunding.deploy();
  await crowdfunding.waitForDeployment();
  const address = await crowdfunding.getAddress();
  console.log("Crowdfunding 合约已部署到:", address);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
