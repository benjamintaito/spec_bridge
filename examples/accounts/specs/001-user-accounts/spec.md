# Feature Specification: User Accounts

**Feature Branch**: `001-user-accounts`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "People sign up with an email and a password and stay signed in on several devices."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Sign up (Priority: P1)

A visitor creates an account with an email address and a password.

**Why this priority**: Nothing else in the product works without an account.

**Independent Test**: Can be fully tested by signing up with a new email and then with the same email again.

**Acceptance Scenarios**:

1. **Given** no account exists for an email, **When** a visitor signs up with it, **Then** the account is created.
2. **Given** an account already exists for an email, **When** a visitor signs up with it, **Then** the sign-up is rejected.

### Edge Cases

- What happens when the email only differs in letter case?

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Every account MUST have a unique email
- **FR-002**: Passwords MUST be at least 12 characters long
- **FR-003**: Email addresses MUST be normalized to lowercase before saving
- **FR-004**: Accounts MUST have a role: member or admin
- **FR-005**: Accounts MUST be locked after five failed sign-in attempts
- **FR-006**: Sessions MUST expire after [NEEDS CLARIFICATION: session lifetime not specified]

### Key Entities

- **Account**: A person who can sign in. Has an email, a password and a role.
- **Session**: One signed-in device of an account.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Visitors can create an account in under 1 minute
