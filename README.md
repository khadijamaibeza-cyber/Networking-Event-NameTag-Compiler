# Networking-Event-NameTag-Compiler

> Builds professional small talk you'll instantly forget.

## Overview

The Networking-Event-NameTag-Compiler is a blockchain-based system designed to streamline professional networking interactions. This platform leverages the Stacks blockchain to create immutable records of networking connections and business card exchanges, ensuring accountability and traceability in professional networking environments.

## Project Description

This smart contract system manages two critical aspects of modern networking events:

1. **LinkedIn Liminal Space** - A connection management system that creates and tracks professional connections destined for polite silence
2. **Business Card Garbage Collector** - An automated lifecycle manager for business cards from initial exchange through final recycling

## Architecture

### Smart Contracts

#### linkedin-liminal-space
Manages the creation, storage, and retrieval of professional networking connections. This contract handles the awkward space between making a connection and actually maintaining it, providing transparent tracking of networking relationships.

**Key Features:**
- Connection creation with timestamps
- Connection status tracking
- Mutual connection verification
- Connection history retrieval

#### business-card-garbage-collector
Handles the complete lifecycle of business card exchanges, from the moment a card is received at an event through its eventual disposal or digitization.

**Key Features:**
- Business card registration
- Lifecycle state management
- Card disposal tracking
- Digital conversion records

## Technical Stack

- **Blockchain**: Stacks
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Version Control**: Git/GitHub

## Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Git installed
- Node.js (for testing)

### Installation

```bash
git clone https://github.com/khadijamaibeza-cyber/Networking-Event-NameTag-Compiler.git
cd Networking-Event-NameTag-Compiler
```

### Running Tests

```bash
clarinet test
```

### Checking Contracts

```bash
clarinet check
```

## Contract Deployment

The contracts can be deployed to the Stacks blockchain using Clarinet:

```bash
clarinet deploy
```

## Use Cases

1. **Professional Networking Events** - Track connections made at conferences and meetups
2. **Business Card Management** - Manage physical and digital business card lifecycle
3. **Connection Analytics** - Analyze networking patterns and connection quality
4. **Sustainability Tracking** - Monitor business card recycling and digital conversion rates

## Security Considerations

- All connections are immutable once created
- Principal-based authentication ensures only card owners can manage their cards
- Transparent transaction history for audit purposes

## Contributing

This is a demonstration project showcasing Clarity smart contract development practices.

## License

MIT License

## Contact

GitHub: [@khadijamaibeza-cyber](https://github.com/khadijamaibeza-cyber)

---

*"Making awkward professional encounters slightly more bearable through blockchain technology."*
