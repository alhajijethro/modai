;; title: ModAI - AI-Powered DAO Moderation System
;; version: 1.0.0
;; summary: Decentralized AI moderation system for DAO governance
;; description: Smart contract providing spam detection, manipulation detection,
;;              and reputation-based moderation for DAO proposals

;; =============================================================================
;; CONSTANTS
;; =============================================================================

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u401))
(define-constant ERR-NOT-FOUND (err u404))
(define-constant ERR-ALREADY-EXISTS (err u409))
(define-constant ERR-INVALID-PARAMS (err u400))
(define-constant ERR-INSUFFICIENT-REPUTATION (err u403))
(define-constant ERR-PROPOSAL-EXPIRED (err u410))
(define-constant ERR-VOTING-CLOSED (err u411))
(define-constant ERR-SPAM-DETECTED (err u412))

;; System constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MIN-REPUTATION u50)
(define-constant SPAM-THRESHOLD u70)
(define-constant MANIPULATION-THRESHOLD u60)
(define-constant PROPOSAL-TIMEOUT-BLOCKS u1008) ;; ~7 days
(define-constant MAX-PROPOSAL-LENGTH u1000)
(define-constant MODERATION-QUORUM u3)
(define-constant REPUTATION-DECAY-RATE u5) ;; 5% decay per period
(define-constant INITIAL-REPUTATION u100)

;; Moderation types
(define-constant MODERATION-SPAM "spam-detection")
(define-constant MODERATION-MANIPULATION "manipulation-detection")
(define-constant MODERATION-QUALITY "quality-assessment")
(define-constant MODERATION-SENTIMENT "sentiment-analysis")

;; =============================================================================
;; DATA VARIABLES
;; =============================================================================

(define-data-var next-proposal-id uint u1)
(define-data-var next-member-id uint u1)
(define-data-var total-proposals uint u0)
(define-data-var contract-enabled bool true)
(define-data-var spam-detection-enabled bool true)
(define-data-var manipulation-detection-enabled bool true)
(define-data-var reputation-threshold uint MIN-REPUTATION)
(define-data-var voting-period uint PROPOSAL-TIMEOUT-BLOCKS)

;; =============================================================================
;; DATA MAPS
;; =============================================================================

;; Member data structure
(define-map members
  { member-address: principal }
  {
    member-id: uint,
    reputation-score: uint,
    total-proposals: uint,
    successful-proposals: uint,
    spam-reports: uint,
    join-block: uint,
    last-activity: uint,
    is-active: bool,
    role: (string-ascii 20)
  }
)

;; Proposal data structure
(define-map proposals
  { proposal-id: uint }
  {
    creator: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    creation-block: uint,
    expiry-block: uint,
    votes-for: uint,
    votes-against: uint,
    status: (string-ascii 20),
    category: (string-ascii 30),
    spam-score: uint,
    manipulation-score: uint,
    quality-score: uint,
    is-flagged: bool,
    moderator-reports: uint
  }
)

;; Voting records
(define-map votes
  { proposal-id: uint, voter: principal }
  {
    vote-type: (string-ascii 10),
    vote-weight: uint,
    vote-block: uint,
    reputation-at-vote: uint
  }
)

;; Moderation reports
(define-map moderation-reports
  { report-id: uint }
  {
    proposal-id: uint,
    moderator: principal,
    report-type: (string-ascii 30),
    score: uint,
    reasoning: (string-ascii 200),
    creation-block: uint,
    is-validated: bool
  }
)

;; Spam detection patterns
(define-map spam-patterns
  { pattern-id: uint }
  {
    pattern-type: (string-ascii 30),
    pattern-value: (string-ascii 100),
    weight: uint,
    detection-count: uint
  }
)

;; Admin roles
(define-map admins
  { admin-address: principal }
  { role: (string-ascii 20), granted-block: uint }
)

;; =============================================================================
;; PRIVATE FUNCTIONS
;; =============================================================================

;; Calculate reputation-weighted vote power
(define-private (calculate-vote-weight (voter principal) (base-weight uint))
  (let
    (
      (member-info (unwrap! (map-get? members { member-address: voter }) u0))
      (reputation (get reputation-score member-info))
    )
    (+ base-weight (/ (* reputation u50) u100))
  )
)

;; Check if content matches spam patterns
(define-private (check-spam-patterns (content (string-ascii 500)))
  (let
    (
      (content-length (len content))
      (spam-indicators u0)
    )
    ;; Simple spam detection logic
    (if (< content-length u20)
      u80 ;; Very short content likely spam
      (if (> content-length u450)
        u30 ;; Very long content less likely spam
        u40 ;; Medium content neutral
      )
    )
  )
)

;; Detect manipulation patterns in voting
(define-private (detect-manipulation (proposal-id uint))
  (let
    (
      (proposal-info (unwrap! (map-get? proposals { proposal-id: proposal-id }) u0))
      (total-votes (+ (get votes-for proposal-info) (get votes-against proposal-info)))
      (vote-ratio (if (> total-votes u0) 
                    (/ (* (get votes-for proposal-info) u100) total-votes) 
                    u50))
    )
    ;; Detect suspicious voting patterns
    (if (or (> vote-ratio u95) (< vote-ratio u5))
      u75 ;; High manipulation score for extreme ratios
      (if (< total-votes u3)
        u60 ;; Medium score for low participation
        u20 ;; Low score for normal patterns
      )
    )
  )
)

;; Calculate quality score based on multiple factors
(define-private (calculate-quality-score (proposal-id uint))
  (let
    (
      (proposal-info (unwrap! (map-get? proposals { proposal-id: proposal-id }) u0))
      (creator-reputation (get-member-reputation (get creator proposal-info)))
      (title-length (len (get title proposal-info)))
      (desc-length (len (get description proposal-info)))
    )
    ;; Combine multiple quality indicators
    (+ 
      (/ creator-reputation u2) ;; 50% weight from creator reputation
      (if (and (> title-length u10) (< title-length u80)) u25 u10) ;; Title quality
      (if (and (> desc-length u50) (< desc-length u400)) u25 u10) ;; Description quality
    )
  )
)

;; Update member reputation based on activity
(define-private (update-member-reputation (member-address principal) (change int))
  (let
    (
      (current-member (unwrap! (map-get? members { member-address: member-address }) false))
      (current-reputation (get reputation-score current-member))
      (new-reputation (if (< change 0)
                       (if (> current-reputation (to-uint (- 0 change)))
                         (- current-reputation (to-uint (- 0 change)))
                         u0)
                       (+ current-reputation (to-uint change))))
    )
    (map-set members
      { member-address: member-address }
      (merge current-member { reputation-score: new-reputation })
    )
  )
)

;; =============================================================================
;; READ-ONLY FUNCTIONS
;; =============================================================================

;; Get member information
(define-read-only (get-member (member-address principal))
  (map-get? members { member-address: member-address })
)

;; Get member reputation score
(define-read-only (get-member-reputation (member-address principal))
  (match (map-get? members { member-address: member-address })
    member-info (get reputation-score member-info)
    u0
  )
)

;; Get proposal information
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

;; Get proposal count
(define-read-only (get-total-proposals)
  (var-get total-proposals)
)

;; Get voting information
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Check if member has sufficient reputation
(define-read-only (has-sufficient-reputation (member-address principal))
  (>= (get-member-reputation member-address) (var-get reputation-threshold))
)

;; Get moderation report
(define-read-only (get-moderation-report (report-id uint))
  (map-get? moderation-reports { report-id: report-id })
)

;; Check if proposal is active
(define-read-only (is-proposal-active (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal-info (and 
                    (< stacks-block-height (get expiry-block proposal-info))
                    (is-eq (get status proposal-info) "active")
                  )
    false
  )
)

;; =============================================================================
;; PUBLIC FUNCTIONS
;; =============================================================================

;; Register as a DAO member
(define-public (register-member (role (string-ascii 20)))
  (let
    (
      (member-id (var-get next-member-id))
    )
    (asserts! (is-none (map-get? members { member-address: tx-sender })) ERR-ALREADY-EXISTS)
    (asserts! (var-get contract-enabled) ERR-UNAUTHORIZED)
    
    (map-set members
      { member-address: tx-sender }
      {
        member-id: member-id,
        reputation-score: INITIAL-REPUTATION,
        total-proposals: u0,
        successful-proposals: u0,
        spam-reports: u0,
        join-block: stacks-block-height,
        last-activity: stacks-block-height,
        is-active: true,
        role: role
      }
    )
    
    (var-set next-member-id (+ member-id u1))
    (ok member-id)
  )
)

;; Create a new proposal
(define-public (create-proposal 
    (title (string-ascii 100)) 
    (description (string-ascii 500))
    (category (string-ascii 30)))
  (let
    (
      (proposal-id (var-get next-proposal-id))
      (spam-score (check-spam-patterns description))
      (expiry-block (+ stacks-block-height (var-get voting-period)))
    )
    (asserts! (is-some (map-get? members { member-address: tx-sender })) ERR-UNAUTHORIZED)
    (asserts! (has-sufficient-reputation tx-sender) ERR-INSUFFICIENT-REPUTATION)
    (asserts! (< spam-score SPAM-THRESHOLD) ERR-SPAM-DETECTED)
    (asserts! (var-get contract-enabled) ERR-UNAUTHORIZED)
    
    (map-set proposals
      { proposal-id: proposal-id }
      {
        creator: tx-sender,
        title: title,
        description: description,
        creation-block: stacks-block-height,
        expiry-block: expiry-block,
        votes-for: u0,
        votes-against: u0,
        status: "active",
        category: category,
        spam-score: spam-score,
        manipulation-score: u0,
        quality-score: (calculate-quality-score proposal-id),
        is-flagged: false,
        moderator-reports: u0
      }
    )
    
    ;; Update member stats
    (let
      (
        (member-info (unwrap! (map-get? members { member-address: tx-sender }) ERR-NOT-FOUND))
      )
      (map-set members
        { member-address: tx-sender }
        (merge member-info 
          { 
            total-proposals: (+ (get total-proposals member-info) u1),
            last-activity: stacks-block-height
          }
        )
      )
    )
    
    (var-set next-proposal-id (+ proposal-id u1))
    (var-set total-proposals (+ (var-get total-proposals) u1))
    (ok proposal-id)
  )
)

;; Vote on a proposal
(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
  (let
    (
      (proposal-info (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-NOT-FOUND))
      (member-info (unwrap! (map-get? members { member-address: tx-sender }) ERR-UNAUTHORIZED))
      (vote-weight (calculate-vote-weight tx-sender u1))
      (vote-type (if vote-for "for" "against"))
    )
    (asserts! (is-proposal-active proposal-id) ERR-VOTING-CLOSED)
    (asserts! (has-sufficient-reputation tx-sender) ERR-INSUFFICIENT-REPUTATION)
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender })) ERR-ALREADY-EXISTS)
    
    ;; Record the vote
    (map-set votes
      { proposal-id: proposal-id, voter: tx-sender }
      {
        vote-type: vote-type,
        vote-weight: vote-weight,
        vote-block: stacks-block-height,
        reputation-at-vote: (get reputation-score member-info)
      }
    )
    
    ;; Update proposal vote counts
    (if vote-for
      (map-set proposals
        { proposal-id: proposal-id }
        (merge proposal-info { votes-for: (+ (get votes-for proposal-info) vote-weight) })
      )
      (map-set proposals
        { proposal-id: proposal-id }
        (merge proposal-info { votes-against: (+ (get votes-against proposal-info) vote-weight) })
      )
    )
    
    ;; Update member activity
    (map-set members
      { member-address: tx-sender }
      (merge member-info { last-activity: stacks-block-height })
    )
    
    (ok true)
  )
)

;; Moderate a proposal (AI-powered analysis)
(define-public (moderate-proposal (proposal-id uint) (moderation-type (string-ascii 30)))
  (let
    (
      (proposal-info (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-NOT-FOUND))
      (moderator-reputation (get-member-reputation tx-sender))
      (moderation-score 
        (if (is-eq moderation-type MODERATION-SPAM)
          (get spam-score proposal-info)
          (if (is-eq moderation-type MODERATION-MANIPULATION)
            (detect-manipulation proposal-id)
            (if (is-eq moderation-type MODERATION-QUALITY)
              (calculate-quality-score proposal-id)
              u50 ;; Default score
            )
          )
        )
      )
    )
    (asserts! (>= moderator-reputation u80) ERR-INSUFFICIENT-REPUTATION) ;; Higher threshold for moderators
    (asserts! (var-get contract-enabled) ERR-UNAUTHORIZED)
    
    ;; Update proposal with moderation results
    (if (is-eq moderation-type MODERATION-SPAM)
      (map-set proposals
        { proposal-id: proposal-id }
        (merge proposal-info 
          { 
            spam-score: moderation-score,
            is-flagged: (> moderation-score SPAM-THRESHOLD),
            moderator-reports: (+ (get moderator-reports proposal-info) u1)
          }
        )
      )
      (if (is-eq moderation-type MODERATION-MANIPULATION)
        (map-set proposals
          { proposal-id: proposal-id }
          (merge proposal-info 
            { 
              manipulation-score: moderation-score,
              is-flagged: (> moderation-score MANIPULATION-THRESHOLD),
              moderator-reports: (+ (get moderator-reports proposal-info) u1)
            }
          )
        )
        (map-set proposals
          { proposal-id: proposal-id }
          (merge proposal-info 
            { 
              quality-score: moderation-score,
              moderator-reports: (+ (get moderator-reports proposal-info) u1)
            }
          )
        )
      )
    )
    
    ;; Reward moderator with reputation
    (update-member-reputation tx-sender 5)
    
    (ok moderation-score)
  )
)

;; Finalize proposal (close voting)
(define-public (finalize-proposal (proposal-id uint))
  (let
    (
      (proposal-info (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-NOT-FOUND))
      (votes-for (get votes-for proposal-info))
      (votes-against (get votes-against proposal-info))
      (total-votes (+ votes-for votes-against))
      (passed (> votes-for votes-against))
      (new-status (if passed "passed" "rejected"))
    )
    (asserts! (>= stacks-block-height (get expiry-block proposal-info)) ERR-VOTING-CLOSED)
    (asserts! (is-eq (get status proposal-info) "active") ERR-VOTING-CLOSED)
    
    ;; Update proposal status
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal-info { status: new-status })
    )
    
    ;; Update creator reputation based on outcome
    (if passed
      (begin
        (update-member-reputation (get creator proposal-info) 10)
        (let
          (
            (creator-info (unwrap! (map-get? members { member-address: (get creator proposal-info) }) ERR-NOT-FOUND))
          )
          (map-set members
            { member-address: (get creator proposal-info) }
            (merge creator-info { successful-proposals: (+ (get successful-proposals creator-info) u1) })
          )
        )
      )
      (update-member-reputation (get creator proposal-info) -5)
    )
    
    (ok passed)
  )
)

;; Admin function: Update system parameters
(define-public (update-system-params 
    (new-spam-threshold uint)
    (new-reputation-threshold uint)
    (new-voting-period uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (var-set reputation-threshold new-reputation-threshold)
    (var-set voting-period new-voting-period)
    (ok true)
  )
)

;; Admin function: Toggle system features
(define-public (toggle-system-feature (feature (string-ascii 20)) (enabled bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (if (is-eq feature "contract")
      (var-set contract-enabled enabled)
      (if (is-eq feature "spam-detection")
        (var-set spam-detection-enabled enabled)
        (if (is-eq feature "manipulation-detection")
          (var-set manipulation-detection-enabled enabled)
          false
        )
      )
    )
    (ok true)
  )
)
