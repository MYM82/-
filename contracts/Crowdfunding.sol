// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

contract Crowdfunding {

    struct Milestone {
        uint256 targetPercent;  // 触发释放所需的筹款比例（如50表示50%）
        uint256 releasePercent; // 达到后释放的资金比例
        bool released;          // 是否已释放
    }

    struct Project {
        uint256 id;
        address payable creator;
        string name;
        string description;
        uint256 goalAmount;
        uint256 raisedAmount;
        uint256 deadline;
        bool ended;
        bool goalReached;
        address[] donorList;
        uint256 releasedAmount;  // 已通过里程碑释放的总金额
    }

    uint256 public projectCount = 0;
    mapping(uint256 => Project) public projects;
    mapping(uint256 => mapping(address => uint256)) public donations;
    mapping(uint256 => address[]) public earlyDonors;
    mapping(uint256 => Milestone[]) public milestones;

    event ProjectCreated(uint256 indexed id, address indexed creator, string name, uint256 goalAmount, uint256 deadline);
    event DonationReceived(uint256 indexed id, address indexed donor, uint256 amount);
    event ProjectEnded(uint256 indexed id, bool goalReached);
    event FundsWithdrawn(uint256 indexed id, address indexed creator, uint256 amount);
    event RefundIssued(uint256 indexed id, address indexed donor, uint256 amount);
    event MilestoneReleased(uint256 indexed id, uint256 milestoneIndex, uint256 amount);

    modifier projectExists(uint256 _id) {
        require(_id < projectCount, "Project does not exist");
        _;
    }
    modifier notEnded(uint256 _id) {
        require(!projects[_id].ended, "Project already ended");
        _;
    }
    modifier isEnded(uint256 _id) {
        require(projects[_id].ended, "Project not yet ended");
        _;
    }

    function createProject(
        string memory _name,
        string memory _description,
        uint256 _goalAmount,
        uint256 _durationDays
    ) external {
        require(bytes(_name).length > 0, "Name cannot be empty");
        require(_goalAmount > 0, "Goal must be > 0");
        require(_durationDays > 0 && _durationDays <= 365, "Duration must be 1-365 days");

        uint256 deadline = block.timestamp + _durationDays * 1 days;
        Project storage p = projects[projectCount];
        p.id = projectCount;
        p.creator = payable(msg.sender);
        p.name = _name;
        p.description = _description;
        p.goalAmount = _goalAmount;
        p.raisedAmount = 0;
        p.deadline = deadline;
        p.ended = false;
        p.goalReached = false;
        p.releasedAmount = 0;

        // 默认添加两个里程碑：50%时释放30%资金，100%时释放剩余70%
        milestones[projectCount].push(Milestone(50, 30, false));
        milestones[projectCount].push(Milestone(100, 70, false));

        emit ProjectCreated(projectCount, msg.sender, _name, _goalAmount, deadline);
        projectCount++;
    }

    function donate(uint256 _id) external payable projectExists(_id) notEnded(_id) {
        require(block.timestamp < projects[_id].deadline, "Deadline passed");
        require(msg.value > 0, "Must send ETH");

        Project storage p = projects[_id];
        if (donations[_id][msg.sender] == 0) {
            p.donorList.push(msg.sender);
            if (earlyDonors[_id].length < 10) earlyDonors[_id].push(msg.sender);
        }
        donations[_id][msg.sender] += msg.value;
        p.raisedAmount += msg.value;

        // 捐款后自动检查并触发里程碑
        _checkMilestones(_id);

        emit DonationReceived(_id, msg.sender, msg.value);
    }

    // 内部函数：检查并自动释放达到条件的里程碑
    function _checkMilestones(uint256 _id) internal {
        Project storage p = projects[_id];
        uint256 currentPercent = p.raisedAmount * 100 / p.goalAmount;

        for (uint256 i = 0; i < milestones[_id].length; i++) {
            Milestone storage m = milestones[_id][i];
            if (!m.released && currentPercent >= m.targetPercent) {
                uint256 releaseAmount = p.raisedAmount * m.releasePercent / 100;
                // 确保合约余额足够
                if (releaseAmount > 0 && address(this).balance >= releaseAmount) {
                    m.released = true;
                    p.releasedAmount += releaseAmount;
                    p.creator.transfer(releaseAmount);
                    emit MilestoneReleased(_id, i, releaseAmount);
                }
            }
        }
    }

    // 发起人手动标记里程碑完成并释放资金
    function releaseMilestone(uint256 _id, uint256 _milestoneIndex) external projectExists(_id) notEnded(_id) {
        Project storage p = projects[_id];
        require(msg.sender == p.creator, "Only creator");
        require(_milestoneIndex < milestones[_id].length, "Invalid milestone");

        Milestone storage m = milestones[_id][_milestoneIndex];
        require(!m.released, "Already released");

        uint256 releaseAmount = p.raisedAmount * m.releasePercent / 100;
        require(releaseAmount > 0, "Nothing to release");

        m.released = true;
        p.releasedAmount += releaseAmount;
        p.creator.transfer(releaseAmount);

        emit MilestoneReleased(_id, _milestoneIndex, releaseAmount);
    }

    function endProject(uint256 _id) external projectExists(_id) notEnded(_id) {
        require(block.timestamp >= projects[_id].deadline, "Deadline not reached");
        Project storage p = projects[_id];
        p.ended = true;
        p.goalReached = p.raisedAmount >= p.goalAmount;
        emit ProjectEnded(_id, p.goalReached);
    }

    function withdrawFunds(uint256 _id) external projectExists(_id) isEnded(_id) {
        Project storage p = projects[_id];
        require(msg.sender == p.creator, "Only creator");
        require(p.goalReached, "Goal not reached");

        // 提取剩余未通过里程碑释放的资金
        uint256 remaining = p.raisedAmount - p.releasedAmount;
        require(remaining > 0, "No funds to withdraw");

        p.releasedAmount = p.raisedAmount; // 标记全部已释放
        p.creator.transfer(remaining);

        emit FundsWithdrawn(_id, msg.sender, remaining);
    }

    function refund(uint256 _id) external projectExists(_id) isEnded(_id) {
        Project storage p = projects[_id];
        require(!p.goalReached, "Goal reached, no refund");

        uint256 donated = donations[_id][msg.sender];
        require(donated > 0, "No donation");

        // 计算已释放比例，退还未释放部分
        uint256 refundAmount;
        if (p.raisedAmount == 0) {
            refundAmount = donated;
        } else {
            // 未释放比例 = (总筹款 - 已释放) / 总筹款
            uint256 unreleasedPercent = (p.raisedAmount - p.releasedAmount) * 1e18 / p.raisedAmount;
            refundAmount = donated * unreleasedPercent / 1e18;
        }

        require(refundAmount > 0, "Nothing to refund");
        donations[_id][msg.sender] = 0;

        payable(msg.sender).transfer(refundAmount);
        emit RefundIssued(_id, msg.sender, refundAmount);
    }

    function getProject(uint256 _id) external view projectExists(_id) returns (
        uint256, address, string memory, string memory,
        uint256, uint256, uint256, bool, bool, uint256, uint256
    ) {
        Project storage p = projects[_id];
        return (p.id, p.creator, p.name, p.description,
                p.goalAmount, p.raisedAmount, p.deadline,
                p.ended, p.goalReached, p.donorList.length, p.releasedAmount);
    }

    function getMilestones(uint256 _id) external view projectExists(_id) returns (
        uint256[] memory targetPercents,
        uint256[] memory releasePercents,
        bool[] memory released
    ) {
        uint256 len = milestones[_id].length;
        targetPercents = new uint256[](len);
        releasePercents = new uint256[](len);
        released = new bool[](len);
        for (uint256 i = 0; i < len; i++) {
            targetPercents[i] = milestones[_id][i].targetPercent;
            releasePercents[i] = milestones[_id][i].releasePercent;
            released[i] = milestones[_id][i].released;
        }
    }

    function getDonors(uint256 _id) external view projectExists(_id) returns (address[] memory) {
        return projects[_id].donorList;
    }

    function getDonation(uint256 _id, address _donor) external view projectExists(_id) returns (uint256) {
        return donations[_id][_donor];
    }

    function getEarlyDonors(uint256 _id) external view projectExists(_id) returns (address[] memory) {
        return earlyDonors[_id];
    }

    function getAllProjectIds() external view returns (uint256[] memory) {
        uint256[] memory ids = new uint256[](projectCount);
        for (uint256 i = 0; i < projectCount; i++) ids[i] = i;
        return ids;
    }
}