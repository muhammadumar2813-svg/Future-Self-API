# Future-Self-API

A blockchain-based smart contract system that helps you negotiate with your future self through dynamic procrastination pricing and intelligent reminder scheduling.

## Overview

Future-Self-API exposes RESTful endpoints for negotiating with who you'll be next week. Built on Stacks blockchain using Clarity smart contracts, this system helps you manage tasks, deadlines, and procrastination through financial incentives and intelligent nudging.

## Architecture

The system consists of two core smart contracts:

### 1. Tomorrow Debt Minimizer (`tomorrow-debt-minimizer.clar`)

Prices procrastination using dynamic pain forecasting. This contract:
- Calculates the cost of delaying tasks based on urgency and importance
- Implements a dynamic penalty system that increases over time
- Tracks debt accumulation when tasks are postponed
- Provides mechanisms for debt repayment through task completion

**Key Features:**
- Task registration with deadline tracking
- Dynamic penalty calculation based on delay duration
- Debt ledger management
- Procrastination cost forecasting
- Task completion verification

### 2. Kind Reminder Orchestrator (`kind-reminder-orchestrator.clar`)

Schedules nudges your future self won't resent. This contract:
- Creates personalized reminder schedules
- Adjusts reminder frequency based on user response patterns
- Implements gentle escalation strategies
- Tracks reminder effectiveness

**Key Features:**
- Customizable reminder scheduling
- Adaptive frequency adjustment
- Multi-channel reminder support
- Response tracking and analytics
- Non-intrusive escalation patterns

## Smart Contract Design

Both contracts are designed with the following principles:
- **No cross-contract calls**: Each contract operates independently
- **No trait usage**: Simple, self-contained logic
- **Gas-optimized**: Efficient operations for cost-effective execution
- **User-centric**: Designed to help, not punish

## Use Cases

1. **Deadline Management**: Set tasks with deadlines and let the system calculate procrastination costs
2. **Habit Formation**: Use gentle reminders to build consistent behaviors
3. **Financial Incentives**: Lock funds that get released upon task completion
4. **Accountability**: Transparent on-chain record of commitments and completions

## Technical Stack

- **Blockchain**: Stacks
- **Smart Contract Language**: Clarity
- **Development Tool**: Clarinet
- **Testing Framework**: Vitest

## Getting Started

### Prerequisites

```bash
clarinet --version
```

### Installation

```bash
git clone <repository-url>
cd Future-Self-API
npm install
```

### Development

Check contract syntax:
```bash
clarinet check
```

Run tests:
```bash
npm test
```

### Contract Deployment

Deploy to Stacks testnet:
```bash
clarinet deploy --testnet
```

## API Endpoints

### Tomorrow Debt Minimizer

- `register-task`: Register a new task with deadline
- `calculate-penalty`: Get current procrastination cost
- `complete-task`: Mark task as complete and clear debt
- `get-task-status`: Query task information
- `get-debt-balance`: Check accumulated debt

### Kind Reminder Orchestrator

- `create-reminder`: Set up a new reminder schedule
- `update-frequency`: Adjust reminder timing
- `log-response`: Record user response to reminder
- `get-reminder-status`: Query reminder configuration
- `pause-reminder`: Temporarily disable reminders

## Data Structures

### Task Structure
```clarity
{
  task-id: uint,
  creator: principal,
  deadline: uint,
  importance: uint,
  status: (string-ascii 20),
  created-at: uint,
  penalty-rate: uint
}
```

### Reminder Structure
```clarity
{
  reminder-id: uint,
  owner: principal,
  frequency: uint,
  last-sent: uint,
  response-rate: uint,
  active: bool
}
```

## Security Considerations

- All functions validate caller identity
- Read-only functions for safe state queries
- Protected state mutations with authorization checks
- Gas limits prevent infinite loops

## Contributing

Contributions are welcome! Please ensure:
- All contracts pass `clarinet check`
- Tests are included for new features
- Code follows Clarity best practices
- Documentation is updated

## License

MIT License

## Support

For questions and support, please open an issue in the repository.

---

**Built with ❤️ for your future self**
