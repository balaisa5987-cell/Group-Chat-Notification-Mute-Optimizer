## Overview

This PR introduces a smart contract system for managing group chat notifications through predictive analytics and decay modeling. The system helps users balance FOMO against notification overload by providing data-driven recommendations.

## Contracts Implemented

### 1. unmute-scroll-regret-predictor.clar (366 lines)

A Clarity smart contract that predicts the likelihood of disappointment after reading accumulated messages.

**Key Features:**
- Regret score calculation based on message count and quality metrics
- Historical tracking of chat states and user feedback
- Confidence scoring system for predictions
- Three-tier recommendation system (unmute-safe, unmute-caution, stay-muted)
- User statistics and accuracy tracking
- Admin pause/resume functionality

**Public Functions:**
- `record-chat-state` - Store chat snapshots for analysis
- `predict-regret` - Generate regret predictions with recommendations
- `submit-feedback` - Submit actual regret scores to improve predictions
- `pause-contract` / `resume-contract` - Admin controls

**Read-Only Functions:**
- `get-chat-state` - Retrieve chat state history
- `get-prediction` - Fetch prediction details
- `get-feedback` - Access feedback records
- `get-user-statistics` - View user-specific stats
- `get-total-predictions` - Global prediction count
- `get-total-feedback` - Global feedback count

### 2. group-relevance-decay-function.clar (420 lines)

A Clarity smart contract that models when active chats transition into notification spam.

**Key Features:**
- Multi-tier decay rate system (fast, medium, slow) based on activity
- Real-time relevance score tracking
- Activity boost calculations for engaged conversations
- Automatic spam detection threshold
- Subscription management with custom notification thresholds
- Historical snapshot and activity logging

**Public Functions:**
- `init-group-tracking` - Initialize tracking for new groups
- `calculate-decay` - Apply time-based decay to relevance scores
- `update-activity` - Boost relevance on new activity
- `subscribe-to-group` - User subscription with preferences
- `pause-contract` / `resume-contract` - Admin controls

**Read-Only Functions:**
- `get-group-info` - Retrieve group metadata
- `get-decay-snapshot` - Access decay history
- `get-activity-log` - View activity records
- `get-subscription` - Check user subscription details
- `should-mute-group` - Boolean mute recommendation
- `group-exists?` - Verify group existence

## Technical Implementation

**Architecture:**
- Independent contracts with no cross-contract calls
- Clean separation of concerns
- Privacy-focused (no message content stored)
- On-chain transparency for all metrics

**Data Structures:**
- Maps for efficient principal-based lookups
- Counter systems for ID generation
- Tuple returns for complex responses
- String-ascii for categorical data

**Security:**
- Owner-only admin functions
- Input validation on all public functions
- Pause mechanism for emergency stops
- Bounds checking on all numeric inputs

## Testing

Both contracts pass `clarinet check` with zero errors.

**Validation includes:**
- Syntax correctness
- Type safety
- Function signature validation
- Data map structure verification

## Code Quality

- **Line Count:** 366 + 420 = 786 total lines
- **Comments:** Comprehensive inline documentation
- **Structure:** Clear separation of constants, variables, maps, and functions
- **Naming:** Descriptive, kebab-case function names
- **Error Handling:** Defined error codes with clear semantics

## Use Cases

1. **Work Groups:** Predict whether catching up on work chats is worthwhile
2. **Social Chats:** Model when friend groups become spam
3. **Community Channels:** Track when communities lose relevance
4. **Family Groups:** Balance staying connected with notification sanity

## Future Enhancements

- Integration with chat platforms
- Machine learning model improvements
- Multi-chain deployment
- Mobile app interface
- Advanced analytics dashboard

## Deployment Readiness

✅ Contracts pass syntax validation  
✅ No cross-contract dependencies  
✅ Clean Clarity code  
✅ Comprehensive error handling  
✅ Admin controls implemented  
✅ Privacy-preserving design  

## Impact

This system provides a novel approach to notification management using blockchain-based predictive models. Users gain:
- Data-driven mute/unmute decisions
- Reduced decision fatigue
- Better signal-to-noise ratio
- Transparent, auditable prediction logic
