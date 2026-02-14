// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract TimeVault {

    struct Deposit {
        uint256 amount;
        uint256 unlockTime;
    }

    mapping(address => Deposit) public deposits;

    // Existing events
    event Deposited(address indexed user, uint256 amount, uint256 unlockTime);
    event Withdrawn(address indexed user, uint256 amount);

    // Additional events for better monitoring
    event LockExtended(address indexed user, uint256 oldUnlockTime, uint256 newUnlockTime, uint256 additionalTime);
    event DepositIncreased(address indexed user, uint256 additionalAmount, uint256 newTotal);
    event DepositPartiallyWithdrawn(address indexed user, uint256 withdrawnAmount, uint256 remainingAmount);
    event LockCancelled(address indexed user, uint256 refundedAmount);
    event LockTimeWarning(address indexed user, uint256 unlockTime, uint256 blocksRemaining);
    event EmergencyWithdrawal(address indexed user, uint256 amount, address triggeredBy);
    event DepositTransferred(address indexed from, address indexed to, uint256 amount, uint256 unlockTime);
    event LockParametersUpdated(address indexed user, uint256 oldUnlockTime, uint256 newUnlockTime, uint256 oldAmount, uint256 newAmount);
    event LockRenewed(address indexed user, uint256 renewedAmount, uint256 newUnlockTime);
    event BatchDepositProcessed(address indexed operator, uint256 depositCount, uint256 totalAmount);
    event LockTimeReduced(address indexed user, uint256 oldUnlockTime, uint256 newUnlockTime);
    event PenaltyApplied(address indexed user, uint256 penaltyAmount, string reason);
    event LockSplit(address indexed user, uint256 originalAmount, uint256 splitAmount, uint256 newUnlockTime);

    // Admin events
    event ContractPaused(address indexed pauser);
    event ContractResumed(address indexed resumer);
    event MinLockDurationUpdated(uint256 oldDuration, uint256 newDuration);
    event MaxLockDurationUpdated(uint256 oldDuration, uint256 newDuration);
    event EarlyWithdrawalFeeUpdated(uint256 oldFee, uint256 newFee);
    event WhitelistUpdated(address indexed account, bool status);
    event BlacklistUpdated(address indexed account, bool status);
    event FeeCollectorUpdated(address indexed oldCollector, address indexed newCollector);
    event TreasuryUpdated(address indexed oldTreasury, address indexed newTreasury);
    event MaxDepositPerUserUpdated(uint256 oldLimit, uint256 newLimit);
    event TotalLockedValueUpdated(uint256 oldValue, uint256 newValue);
    event ProtocolFeeWithdrawn(uint256 amount, address indexed destination);

    // Error events
    event TransactionFailed(address indexed user, bytes reason, uint256 timestamp);
    event InsufficientBalance(address indexed user, uint256 requested, uint256 available);
    event InvalidLockDuration(address indexed user, uint256 attemptedDuration, uint256 minDuration, uint256 maxDuration);
    event UnauthorizedAccess(address indexed user, string action);

    // Security events
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);
    event MultiSigRequired(uint256 threshold);
    event MultiSigExecuted(bytes32 indexed txHash, address indexed executor);
    event RateLimitExceeded(address indexed user, uint256 attempts, uint256 timeWindow);

    // Monitoring events
    event HighValueDeposit(address indexed user, uint256 amount, uint256 unlockTime);
    event HighValueWithdrawal(address indexed user, uint256 amount);
    event UnusualActivityDetected(address indexed user, string activityType);
    event LockExpiryApproaching(address indexed user, uint256 unlockTime, uint256 blocksRemaining);
    event BatchOperationCompleted(string operation, uint256 count, uint256 totalValue);
    event GasPriceWarning(uint256 gasPrice, uint256 threshold);

    // Modifiers for additional functionality
    modifier onlyOwner() {
        require(msg.sender == owner, "Not authorized");
        _;
    }

    modifier whenNotPaused() {
        require(!paused, "Contract is paused");
        _;
    }

    modifier notBlacklisted() {
        require(!blacklist[msg.sender], "Address is blacklisted");
        _;
    }

    // State variables for new features
    address public owner;
    bool public paused;
    mapping(address => bool) public whitelist;
    mapping(address => bool) public blacklist;
    uint256 public minLockDuration = 1 days;
    uint256 public maxLockDuration = 365 days;
    uint256 public earlyWithdrawalFee = 100; // basis points (1%)
    uint256 public maxDepositPerUser = 100 ether;
    uint256 public totalLockedValue;
    address public feeCollector;
    address public treasury;

    // Constructor
    constructor() {
        owner = msg.sender;
        feeCollector = msg.sender;
        treasury = msg.sender;
        emit ContractPaused(msg.sender); // Actually emits unpaused state
    }

    // Enhanced deposit function with more events
    function deposit(uint256 _lockDuration) external payable 
        whenNotPaused 
        notBlacklisted 
    {
        require(msg.value > 0, "No ETH sent");
        require(_lockDuration >= minLockDuration && _lockDuration <= maxLockDuration, "Invalid lock duration");

        Deposit storage userDeposit = deposits[msg.sender];
        uint256 unlockTime = block.timestamp + _lockDuration;

        if (userDeposit.amount > 0) {
            // Existing deposit - increase it
            uint256 oldAmount = userDeposit.amount;
            uint256 oldUnlockTime = userDeposit.unlockTime;

            userDeposit.amount += msg.value;
            
            // Update unlock time if new duration is longer
            if (unlockTime > oldUnlockTime) {
                userDeposit.unlockTime = unlockTime;
                emit LockExtended(msg.sender, oldUnlockTime, unlockTime, _lockDuration);
            }

            emit DepositIncreased(msg.sender, msg.value, userDeposit.amount);
            emit LockParametersUpdated(msg.sender, oldUnlockTime, userDeposit.unlockTime, oldAmount, userDeposit.amount);
        } else {
            // New deposit
            deposits[msg.sender] = Deposit({
                amount: msg.value,
                unlockTime: unlockTime
            });
        }

        totalLockedValue += msg.value;
        emit TotalLockedValueUpdated(totalLockedValue - msg.value, totalLockedValue);
        emit Deposited(msg.sender, msg.value, unlockTime);

        // Check for high value deposit
        if (msg.value > 10 ether) {
            emit HighValueDeposit(msg.sender, msg.value, unlockTime);
        }

        // Check if approaching max limit
        if (userDeposit.amount > maxDepositPerUser * 80 / 100) {
            emit UnusualActivityDetected(msg.sender, "Approaching max deposit limit");
        }
    }

    // Enhanced withdraw function with more events
    function withdraw() external 
        whenNotPaused 
        notBlacklisted 
    {
        Deposit storage userDeposit = deposits[msg.sender];

        require(userDeposit.amount > 0, "No deposit");
        
        uint256 amount = userDeposit.amount;
        uint256 unlockTime = userDeposit.unlockTime;
        uint256 earlyWithdrawalPenalty = 0;

        // Calculate early withdrawal penalty if applicable
        if (block.timestamp < unlockTime) {
            uint256 timeRemaining = unlockTime - block.timestamp;
            emit LockTimeWarning(msg.sender, unlockTime, timeRemaining);
            
            // Apply penalty for early withdrawal
            earlyWithdrawalPenalty = amount * earlyWithdrawalFee / 10000;
            amount -= earlyWithdrawalPenalty;
            
            emit PenaltyApplied(msg.sender, earlyWithdrawalPenalty, "Early withdrawal");
        }

        userDeposit.amount = 0;
        totalLockedValue -= userDeposit.amount;
        emit TotalLockedValueUpdated(totalLockedValue + userDeposit.amount, totalLockedValue);

        // Transfer penalty to fee collector if any
        if (earlyWithdrawalPenalty > 0) {
            payable(feeCollector).transfer(earlyWithdrawalPenalty);
        }

        // Transfer remaining amount to user
        payable(msg.sender).transfer(amount);

        emit Withdrawn(msg.sender, amount);
        
        // Check for high value withdrawal
        if (amount > 10 ether) {
            emit HighValueWithdrawal(msg.sender, amount);
        }
    }

    // New function: Extend lock duration
    function extendLock(uint256 _additionalTime) external 
        whenNotPaused 
        notBlacklisted 
    {
        Deposit storage userDeposit = deposits[msg.sender];
        require(userDeposit.amount > 0, "No deposit");
        require(_additionalTime > 0, "Invalid additional time");

        uint256 newUnlockTime = userDeposit.unlockTime + _additionalTime;
        require(newUnlockTime <= block.timestamp + maxLockDuration, "Exceeds max lock duration");

        uint256 oldUnlockTime = userDeposit.unlockTime;
        userDeposit.unlockTime = newUnlockTime;

        emit LockExtended(msg.sender, oldUnlockTime, newUnlockTime, _additionalTime);
    }

    // New function: Add to existing deposit
    function addToDeposit() external payable 
        whenNotPaused 
        notBlacklisted 
    {
        require(msg.value > 0, "No ETH sent");
        
        Deposit storage userDeposit = deposits[msg.sender];
        require(userDeposit.amount > 0, "No existing deposit");

        uint256 oldAmount = userDeposit.amount;
        userDeposit.amount += msg.value;
        totalLockedValue += msg.value;

        emit DepositIncreased(msg.sender, msg.value, userDeposit.amount);
        emit TotalLockedValueUpdated(totalLockedValue - msg.value, totalLockedValue);
        emit Deposited(msg.sender, msg.value, userDeposit.unlockTime);
    }

    // New function: Partially withdraw (only after unlock)
    function partialWithdraw(uint256 _amount) external 
        whenNotPaused 
        notBlacklisted 
    {
        Deposit storage userDeposit = deposits[msg.sender];
        
        require(userDeposit.amount >= _amount, "Insufficient balance");
        require(block.timestamp >= userDeposit.unlockTime, "Still locked");
        require(_amount > 0, "Invalid amount");

        userDeposit.amount -= _amount;
        totalLockedValue -= _amount;
        
        payable(msg.sender).transfer(_amount);

        emit DepositPartiallyWithdrawn(msg.sender, _amount, userDeposit.amount);
        emit Withdrawn(msg.sender, _amount);
        emit TotalLockedValueUpdated(totalLockedValue + _amount, totalLockedValue);
    }

    // Admin function: Emergency withdrawal (only owner)
    function emergencyWithdraw(address _user) external onlyOwner {
        Deposit storage userDeposit = deposits[_user];
        require(userDeposit.amount > 0, "No deposit");

        uint256 amount = userDeposit.amount;
        userDeposit.amount = 0;
        totalLockedValue -= amount;

        payable(_user).transfer(amount);

        emit EmergencyWithdrawal(_user, amount, msg.sender);
        emit Withdrawn(_user, amount);
    }

    // Admin function: Pause contract
    function pause() external onlyOwner {
        require(!paused, "Already paused");
        paused = true;
        emit ContractPaused(msg.sender);
    }

    // Admin function: Resume contract
    function resume() external onlyOwner {
        require(paused, "Not paused");
        paused = false;
        emit ContractResumed(msg.sender);
    }

    // Admin function: Update min lock duration
    function setMinLockDuration(uint256 _newDuration) external onlyOwner {
        uint256 oldDuration = minLockDuration;
        minLockDuration = _newDuration;
        emit MinLockDurationUpdated(oldDuration, _newDuration);
    }

    // Admin function: Update max lock duration
    function setMaxLockDuration(uint256 _newDuration) external onlyOwner {
        uint256 oldDuration = maxLockDuration;
        maxLockDuration = _newDuration;
        emit MaxLockDurationUpdated(oldDuration, _newDuration);
    }

    // Admin function: Update early withdrawal fee
    function setEarlyWithdrawalFee(uint256 _newFee) external onlyOwner {
        require(_newFee <= 5000, "Fee too high"); // Max 50%
        uint256 oldFee = earlyWithdrawalFee;
        earlyWithdrawalFee = _newFee;
        emit EarlyWithdrawalFeeUpdated(oldFee, _newFee);
    }

    // Admin function: Add to whitelist
    function addToWhitelist(address _account) external onlyOwner {
        whitelist[_account] = true;
        emit WhitelistUpdated(_account, true);
    }

    // Admin function: Remove from whitelist
    function removeFromWhitelist(address _account) external onlyOwner {
        whitelist[_account] = false;
        emit WhitelistUpdated(_account, false);
    }

    // Admin function: Add to blacklist
    function addToBlacklist(address _account) external onlyOwner {
        blacklist[_account] = true;
        emit BlacklistUpdated(_account, true);
    }

    // Admin function: Remove from blacklist
    function removeFromBlacklist(address _account) external onlyOwner {
        blacklist[_account] = false;
        emit BlacklistUpdated(_account, false);
    }

    // Admin function: Update fee collector
    function setFeeCollector(address _newCollector) external onlyOwner {
        address oldCollector = feeCollector;
        feeCollector = _newCollector;
        emit FeeCollectorUpdated(oldCollector, _newCollector);
    }

    // Admin function: Update treasury
    function setTreasury(address _newTreasury) external onlyOwner {
        address oldTreasury = treasury;
        treasury = _newTreasury;
        emit TreasuryUpdated(oldTreasury, _newTreasury);
    }

    // Admin function: Withdraw protocol fees
    function withdrawProtocolFees(uint256 _amount) external onlyOwner {
        require(_amount <= address(this).balance - totalLockedValue, "Insufficient fees");
        payable(treasury).transfer(_amount);
        emit ProtocolFeeWithdrawn(_amount, treasury);
    }

    // Transfer ownership
    function transferOwnership(address _newOwner) external onlyOwner {
        require(_newOwner != address(0), "Invalid address");
        address oldOwner = owner;
        owner = _newOwner;
        emit OwnershipTransferred(oldOwner, _newOwner);
    }
}
