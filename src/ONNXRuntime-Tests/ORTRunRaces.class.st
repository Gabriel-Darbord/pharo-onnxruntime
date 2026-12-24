"
I ask for runs, and let other processes cancel them, wait too short a time, give up, and close the inputs and the session, all at random moments. Processes are also terminated then: some that wait, some that ask for runs, and the one that makes the runs. Then I check that each run ended once, in a way that somebody asked for, that everybody saw the same end, and that another session still answers right.

The seed says what happens and when. The processors decide who wins, so two rounds with the same seed can end in two ways.

Example:

	| races |
	races := ORTRunRaces new.
	(1 to: 100) do: [ :seed | races playWith: seed ].
	races outcomes.   ""a Bag('completed' 'cancelled before the start' ...)""
	races problems.   ""nothing""

Instance variables:
- random: gives the choices of the current seed
- outcomes: a bag with a string for the end of each run
- problems: strings, what was not as it must be
- expected: the right answers, by how many steps the model makes
"
Class {
	#name : 'ORTRunRaces',
	#superclass : 'Object',
	#instVars : [
		'random',
		'outcomes',
		'problems',
		'expected'
	],
	#category : 'ONNXRuntime-Tests-Support',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Support'
}

{ #category : 'private' }
ORTRunRaces >> answerAfter: anInteger [
	"What another session answers without the queue."

	^ expected at: anInteger ifAbsentPut: [
			  ORTSession onBytes: ORTTestModels repeatedProduct do: [ :session |
					  (session evaluate: {
							   ('steps' -> anInteger).
							   ('x' -> self matrix) }) at: 'y' ] ]
]

{ #category : 'private' }
ORTRunRaces >> askAgainAndAgain: aSession [
	"Answer a process that asks for runs, and gives each of them up, until it is terminated or the session is closed."

	^ [
		  [
			  [
				  (aSession evaluateAsync: {
						   ('steps' -> 1).
						   ('x' -> #( #( 1 ) )) }) cancel.
				  Processor yield ] repeat ]
			  on: ORTClosedError , ORTRunRefusedError
			  do: [ :error | error return ] ] forkAt: Processor userBackgroundPriority + 1
]

{ #category : 'private' }
ORTRunRaces >> chance: anInteger [
	"True once in so many times."

	^ (random nextInteger: anInteger) = 1
]

{ #category : 'private' }
ORTRunRaces >> check: aRound endingWith: anObject [
	"Answer how the run ended, and note what is wrong with it."

	| state |
	state := (aRound at: #run) state.
	state = #cancelled ifTrue: [
			(aRound at: #isCancelled) ifFalse: [ problems add: 'nobody cancelled it' ].
			anObject = ORTRunCancelledError ifFalse: [ problems add: 'another end than cancelled: ' , anObject printString ].
			^ self kindOfCancel: (aRound at: #run) ].
	state = #failed ifTrue: [
			((aRound at: #isWrong) and: [ anObject = ORTStatusError ]) ifFalse: [
				problems add: 'it must not fail: ' , anObject printString ].
			^ 'failed' ].
	(self isRight: anObject in: aRound) ifFalse: [
		problems add: 'a wrong answer after this number of steps: ' , (aRound at: #steps) printString ].
	^ 'completed'
]

{ #category : 'private' }
ORTRunRaces >> checkAnotherSession [

	| answer |
	answer := ORTSession
		          onBytes: ORTTestModels squares
		          do: [ :session | (session evaluateAsync: { ('X' -> #( #( 1 2 ) #( 3 4 ) #( 5 6 ) )) }) wait at: 'Y' ].
	answer = #( #( 1.0 4.0 ) #( 9.0 16.0 ) #( 25.0 36.0 ) ) ifFalse: [ problems add: 'another session answers something else' ]
]

{ #category : 'private' }
ORTRunRaces >> disturb: aRound closing: tensors [
	"A run that takes days is always cancelled, and others often."

	| actions run |
	run := aRound at: #run.
	actions := self terminationsIn: aRound.
	actions add: [ tensors do: [ :each | each close ] ].
	aRound at: #isCancelled put: ((aRound at: #steps) > 1000 or: [ self chance: 2 ]).
	(aRound at: #isCancelled) ifTrue: [
			actions add: [ run cancel ].
			(self chance: 4) ifTrue: [ actions add: [ run cancel ] ] ].
	(self chance: 2) ifTrue: [ actions add: [ (aRound at: #seen) add: (self endOf: run waitingAtMost: 2 milliSeconds) ] ].
	(self chance: 2) ifTrue: [ actions add: [ (aRound at: #seen) add: (self endOf: run waitingAtMost: 1 minute) ] ].
	aRound at: #done put: (self fork: actions)
]

{ #category : 'private' }
ORTRunRaces >> endOf: aRun waitingAtMost: aDuration [
	"What a process that waits gets: a dictionary, the class of an error, or nil when it did not wait long enough."

	^ [ aRun waitAtMost: aDuration ifTimedOut: [ nil ] ]
		  on: ORTError
		  do: [ :error | error class ]
]

{ #category : 'private' }
ORTRunRaces >> finish: aRound [

	| run end |
	run := aRound at: #run.
	(aRound at: #done) do: [ :each | each wait ].
	end := self endOf: run waitingAtMost: 1 minute.
	end ifNil: [ ^ problems add: 'a run did not end' ].
	((aRound at: #seen) allSatisfy: [ :each | each isNil or: [ each == end ] ]) ifFalse: [
		problems add: 'two processes saw two ends' ].
	outcomes add: (self check: aRound endingWith: end).
	(aRound at: #isNative) ifTrue: [ run discard ]
]

{ #category : 'private' }
ORTRunRaces >> fork: actions [
	"Answer the semaphores that say when each of them is over."

	^ actions collect: [ :action |
			  | done delay |
			  done := Semaphore new.
			  delay := (random nextInteger: 8) - 1.
			  [
				  delay milliSeconds wait.
				  [ action value ]
					  on: Error
					  do: [ :error | problems add: 'an action failed: ' , error description ].
				  done signal ] forkAt: Processor userBackgroundPriority + (random nextInteger: 3).
			  done ]
]

{ #category : 'initialization' }
ORTRunRaces >> initialize [

	super initialize.
	outcomes := Bag new.
	problems := OrderedCollection new.
	expected := Dictionary new
]

{ #category : 'private' }
ORTRunRaces >> isRight: aDictionary in: aRound [
	"Without a step, the model answers its input, also when that one is wrong."

	| value |
	value := aDictionary at: 'y'.
	(aRound at: #isNative) ifTrue: [ value := value asPharoValue ].
	(aRound at: #isWrong) ifTrue: [ ^ (aRound at: #steps) = 0 ].
	^ value = (self answerAfter: (aRound at: #steps))
]

{ #category : 'private' }
ORTRunRaces >> kindOfCancel: aRun [

	^ [ aRun wait ]
		  on: ORTRunCancelledError
		  do: [ :error |
				  error hasStarted
					  ifFalse: [ 'cancelled before the start' ]
					  ifTrue: [ error runtimeError ifNil: [ 'cancelled after the work' ] ifNotNil: [ 'cancelled during the work' ] ] ]
]

{ #category : 'private' }
ORTRunRaces >> matrix [

	^ (1 to: 32) collect: [ :row | (1 to: 32) collect: [ :column | row * 7 + (column * 3) \\ 11 - 5 / 20 ] ]
]

{ #category : 'accessing' }
ORTRunRaces >> outcomes [

	^ outcomes
]

{ #category : 'playing' }
ORTRunRaces >> playWith: aSeed [
	"One to three runs of one session."

	| session |
	random := Random seed: aSeed.
	session := ORTSession onBytes: ORTTestModels repeatedProduct options: (ORTSessionOptions new
			            intraOpThreads: 1;
			            yourself).
	session closeAfter: [ :each |
			| rounds |
			rounds := (1 to: (random nextInteger: 3)) collect: [ :index | self startIn: each ].
			(self chance: 4) ifTrue: [ each close ].
			rounds do: [ :round | self finish: round ] ].
	self checkAnotherSession
]

{ #category : 'accessing' }
ORTRunRaces >> problems [

	^ problems
]

{ #category : 'private' }
ORTRunRaces >> startIn: aSession [
	"Ask for a run, and start the processes that disturb it. A wrong run gets a matrix that cannot be multiplied by itself."

	| round steps matrix |
	round := Dictionary new.
	round at: #session put: aSession.
	round at: #steps put: (self stepsToChoose atRandom: random).
	round at: #isWrong put: (self chance: 6).
	round at: #isNative put: (self chance: 2).
	steps := ORTTensor from: (round at: #steps) type: #int64.
	matrix := ORTTensor
		          from: ((round at: #isWrong)
				           ifTrue: [ #( #( 1 2 3 ) #( 4 5 6 ) ) ]
				           ifFalse: [ self matrix ])
		          type: #float.
	round at: #run put: ((round at: #isNative)
			 ifTrue: [
					 aSession runAsync: {
							 ('steps' -> steps).
							 ('x' -> matrix) } ]
			 ifFalse: [
					 aSession evaluateAsync: {
							 ('steps' -> steps asPharoValue).
							 ('x' -> matrix asPharoValue) } ]).
	round at: #seen put: OrderedCollection new.
	self disturb: round closing: {
			steps.
			matrix }.
	^ round
]

{ #category : 'private' }
ORTRunRaces >> stepsToChoose [
	"From a run that is over at once to one that takes some milliseconds, and one that takes days."

	^ #( 0 1 30 300 1000 1000000000000 )
]

{ #category : 'private' }
ORTRunRaces >> terminateDispatcher [
	"As the process browser does."

	(ORTRuntime current runQueue instVarNamed: #dispatcher) ifNotNil: [ :process | process terminate ]
]

{ #category : 'private' }
ORTRunRaces >> terminationsIn: aRound [
	"Terminate a process that waits for the run, the one that makes the runs, and one that asks for others."

	| actions |
	actions := OrderedCollection new.
	(self chance: 3) ifTrue: [
			| waiter |
			waiter := [ (aRound at: #run) awaitEnd ] forkAt: Processor userBackgroundPriority + 2.
			actions add: [ waiter terminate ] ].
	(self chance: 3) ifTrue: [ actions add: [ self terminateDispatcher ] ].
	(self chance: 3) ifTrue: [
			| asker |
			asker := self askAgainAndAgain: (aRound at: #session).
			actions add: [ asker terminate ] ].
	^ actions
]
