# TimeVault

Simple ETH timelock vault.

## Overview

TimeVault allows users to lock ETH for a custom period.
Funds cannot be withdrawn before unlock time.

## Features

- Per-user vault
- Configurable lock duration
- Minimal logic
- No owner privileges

## Security Notes

- No upgradeability
- No emergency withdraw
- Each address has one vault slot

## Potential Use Cases

- Personal savings lock
- DAO vesting delay
- Grant streaming base layer

## Roadmap

- ERC20 support
- Multi-deposit support
- Frontend dashboard
