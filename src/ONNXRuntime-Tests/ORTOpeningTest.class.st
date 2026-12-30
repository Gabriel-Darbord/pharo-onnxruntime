"
I check that the image works while a model opens: what those who wait get, and what happens when the opening is cancelled, when a process that waits is terminated, and when the image is saved.

One of my models takes about half a second to open: see scripts/test_models.py.

Instance variables:
- queue: the ORTRunQueue of the current runtime for the openings
"
Class {
	#name : 'ORTOpeningTest',
	#superclass : 'ORTTestCase',
	#instVars : [
		'queue'
	],
	#category : 'ONNXRuntime-Tests-Sessions',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Sessions'
}

{ #category : 'private' }
ORTOpeningTest >> assertCancelled: anOpening [
	"Answer the error that a process gets which waits."

	[
		anOpening wait.
		self fail: 'It was cancelled' ]
		on: ORTRunCancelledError
		do: [ :error |
				self assert: anOpening state equals: #cancelled.
				self assert: (error messageText beginsWith: 'The opening of the model was cancelled').
				^ error ]
]

{ #category : 'private' }
ORTOpeningTest >> assertWorks: aSession [

	self
		assert: ((aSession evaluate: {
					  ('a' -> #( #( 1 2 ) )).
					  ('b' -> #( #( 3 4 ) )) }) at: 'sum')
		equals: #( #( 4.0 6.0 ) )
]

{ #category : 'running' }
ORTOpeningTest >> setUp [

	super setUp.
	queue := self needLibrary openingQueue
]

{ #category : 'private' }
ORTOpeningTest >> slowOpening [

	^ ORTSession onBytesAsync: ORTTestModels slowToOpen
]

{ #category : 'running' }
ORTOpeningTest >> tearDown [

	queue ifNotNil: [ (queue cancelAllBecause: 'the test is over') do: [ :each | each awaitEnd ] ].
	super tearDown
]

{ #category : 'private' }
ORTOpeningTest >> terminateDispatcher [
	"As the process browser does."

	(queue instVarNamed: #dispatcher) ifNotNil: [ :process | process terminate ]
]

{ #category : 'tests - opening' }
ORTOpeningTest >> testBytes [

	| opening |
	opening := ORTSession onBytesAsync: ORTTestModels arithmetic.
	opening wait closeAfter: [ :session |
			self assert: session file isNil.
			self assertWorks: session ]
]

{ #category : 'tests - opening' }
ORTOpeningTest >> testBytesAreForgotten [
	"The bytes of a large model must not stay in the image with whoever keeps the opening."

	| bytes opening |
	bytes := WeakArray with: ORTTestModels arithmetic.
	opening := ORTSession onBytesAsync: bytes first.
	opening wait closeAfter: [ :session |
			self collectGarbage.
			self assert: bytes first isNil ]
]

{ #category : 'tests - cancelling' }
ORTOpeningTest >> testCancelBeforeTheStart [
	"The opening leaves the queue at once, although the one before it goes on."

	| ledger |
	ledger := ORTLedgerTable watch: [
			          | first second |
			          first := self slowOpening.
			          second := ORTSession onBytesAsync: ORTTestModels arithmetic.
			          self assert: second cancel.
			          self assert: second isFinished.
			          self assert: queue unfinishedRuns equals: { first }.
			          self deny: (self assertCancelled: second) hasStarted.
			          first wait close ].
	self assert: (ledger calls occurrencesOf: 'CreateSessionFromArray') equals: 1.
	self assertBalanced: ledger
]

{ #category : 'tests - cancelling' }
ORTOpeningTest >> testCancelBetweenTheWorkAndTheEnd [
	"The model is open, and nobody got the session yet, because this process holds the mutex of the runtime. The cancel wins, and the model is released."

	| ledger |
	ledger := ORTLedgerTable watch: [
			          | opening error |
			          opening := self slowOpening.
			          self waitUntilRunning: opening.
			          queue runtime critical: [
					          (opening instVarNamed: #call) wait.
					          self assert: opening cancel ].
			          error := self assertCancelled: opening.
			          self assert: error hasStarted.
			          self assert: error runtimeError isNil ].
	self assert: (ledger calls occurrencesOf: 'ReleaseSession') equals: 1.
	self assertBalanced: ledger
]

{ #category : 'tests - cancelling' }
ORTOpeningTest >> testCancelDuringTheOpening [

	| ledger |
	ledger := ORTLedgerTable watch: [
			          | opening error |
			          opening := self slowOpening.
			          self waitUntilRunning: opening.
			          10 milliSeconds wait.
			          self assert: opening cancel.
			          self assert: opening cancel.
			          error := self assertCancelled: opening.
			          self assert: error hasStarted.
			          self assert: error runtimeError codeName equals: 'ORT_MODEL_LOAD_CANCELED'.
			          "The next one is as if nothing had happened."
			          ORTSession onBytes: ORTTestModels arithmetic do: [ :session | self assertWorks: session ] ].
	self assertBalanced: ledger.
	self assert: ledger releasesElsewhere equals: 0
]

{ #category : 'tests - cancelling' }
ORTOpeningTest >> testDiscard [
	"During the opening, and after the end. After the end, a cancel changes nothing."

	| ledger |
	ledger := ORTLedgerTable watch: [
			          | opening session |
			          opening := self slowOpening.
			          self waitUntilRunning: opening.
			          2 timesRepeat: [ opening discard ].
			          self assertCancelled: opening.
			          opening := ORTSession onBytesAsync: ORTTestModels arithmetic.
			          session := opening wait.
			          self deny: opening cancel.
			          self assertWorks: session.
			          2 timesRepeat: [ opening discard ].
			          self assert: session isClosed ].
	self assertBalanced: ledger
]

{ #category : 'tests - errors' }
ORTOpeningTest >> testErrorInAName [
	"The model is open, and one of its names cannot be read. The model is released."

	| ledger |
	ledger := ORTLedgerTable watch: [
			          | opening |
			          opening := ORTSession onBytesAsync:
				                     (ORTTestModels strings copyReplaceAll: 'text' asByteArray with: #[ 116 101 120 255 ]).
			          self should: [ opening wait ] raise: ORTInvalidStringError.
			          self assert: opening state equals: #failed ].
	self assert: (ledger calls occurrencesOf: 'ReleaseSession') equals: 1.
	self assertBalanced: ledger
]

{ #category : 'tests - errors' }
ORTOpeningTest >> testErrorReachesEveryWaiter [
	"An error for each one, also when the opening ended before."

	| file opening errors |
	file := FileLocator temp asFileReference / 'no such model.onnx'.
	opening := ORTSession onFileAsync: file.
	errors := (1 to: 3) collect: [ :each |
			          [ opening wait ]
				          on: ORTStatusError
				          do: [ :error | error ] ].
	errors do: [ :each |
			self assert: each function equals: 'CreateSession'.
			self assert: (each messageText includesSubstring: file fullName) ].
	self assert: errors asIdentitySet size equals: 3.
	self assert: opening state equals: #failed.
	self deny: opening cancel.
	opening discard.
	self assert: opening state equals: #failed
]

{ #category : 'tests - errors' }
ORTOpeningTest >> testFailureOfEachCall [
	"Make the first native call fail, then the second one, and so on until all goes well."

	self withModelFile: [ :file |
			| ledger number |
			number := 0.
			[
				number := number + 1.
				ledger := ORTLedgerTable
					          watch: [
							          [
								          (ORTSession onFileAsync: file options: (ORTSessionOptions new
										            intraOpThreads: 1;
										            yourself)) wait close ]
								          on: ORTStatusError
								          do: [ :error | self assert: (error messageText includesSubstring: 'made to fail') ] ]
					          failingAt: number.
				self assertBalanced: ledger.
				self assert: ledger releasesElsewhere equals: 0.
				ledger callFailed ] whileTrue.
			self assert: number > 20 ]
]

{ #category : 'tests - opening' }
ORTOpeningTest >> testFile [

	self withModelFile: [ :file |
			| options opening |
			options := ORTSessionOptions new
				           optimizationLevel: #none;
				           yourself.
			opening := ORTSession onFileAsync: file fullName options: options.
			opening wait closeAfter: [ :session |
					self assert: opening state equals: #completed.
					self assert: session file equals: file.
					self assert: session options optimizationLevel equals: #none.
					self assertWorks: session ] ]
]

{ #category : 'tests - waiting' }
ORTOpeningTest >> testForgottenOpening [
	"Nobody waits for it. The garbage collector releases the model."

	| ledger |
	ledger := ORTLedgerTable watch: [
			          3 timesRepeat: [ ORTSession onBytesAsync: ORTTestModels arithmetic ].
			          [ queue unfinishedRuns isEmpty ] whileFalse: [ 1 milliSecond wait ].
			          self collectGarbage ].
	self assert: (ledger calls occurrencesOf: 'CreateSessionFromArray') equals: 3.
	self assertBalanced: ledger
]

{ #category : 'tests - image' }
ORTOpeningTest >> testOpeningOfAnotherProcess [
	"An opening that no shutdown ended, in an image that was started again. The thread that would have ended it does not exist any more, so nobody waits for it."

	| runtime opening |
	runtime := ORTRuntime new.
	runtime instVarNamed: #workingSession put: Object new.
	"The queue has the priority of the runs here, which is below the one of the test. So the opening does not begin before the start of the image."
	runtime openingQueue beForRuns.
	opening := ORTOpening new
		           session: ORTSession new
		           function: 'CreateSession'
		           source: #(  )
		           runtime: runtime;
		           submit;
		           yourself.
	self assert: (ORTRunQueue busyQueues includes: runtime openingQueue).
	ORTRunQueue startUp: true.
	self assertEmpty: ORTRunQueue busyQueues.
	self assert: ((self assertCancelled: opening) messageText includesSubstring: 'started again')
]

{ #category : 'tests - options' }
ORTOpeningTest >> testOptionsAreReadAtOnce [
	"One object with options can serve for several models, and change between them. An opening that waits for its turn uses what the object said when the message was sent. Without a level, the library is not told one."

	| ledger |
	ledger := ORTLedgerTable watch: [
			          | options first second |
			          options := ORTSessionOptions new.
			          first := self slowOpening.
			          second := ORTSession onBytesAsync: ORTTestModels arithmetic options: options.
			          options optimizationLevel: #all.
			          self assert: second state equals: #queued.
			          first wait close.
			          second wait closeAfter: [ :session |
					          self assert: session options optimizationLevel isNil.
					          self assertWorks: session ] ].
	self assert: (ledger calls occurrencesOf: 'CreateSessionOptions') equals: 2.
	self deny: (ledger calls includes: 'SetSessionGraphOptimizationLevel')
]

{ #category : 'tests - options' }
ORTOpeningTest >> testOptionsOfASessionThatIsOpenedAgain [
	"The session is there already, so that another process can change its options while it waits for its turn."

	self withModelFile: [ :file |
			| ledger |
			ledger := ORTLedgerTable watch: [
					          | session first done |
					          session := ORTSession onFile: file.
					          first := self slowOpening.
					          done := Semaphore new.
					          [ [ session reopen ] ensure: [ done signal ] ] forkAt: Processor activePriority + 1.
					          self assert: queue unfinishedRuns size equals: 2.
					          session options optimizationLevel: #all.
					          first wait close.
					          self deny: (done waitTimeoutSeconds: 10).
					          self assertWorks: session.
					          session close ].
			self deny: (ledger calls includes: 'SetSessionGraphOptimizationLevel') ]
]

{ #category : 'tests - opening' }
ORTOpeningTest >> testOrder [
	"One model after the other."

	| first second |
	first := self slowOpening.
	second := ORTSession onBytesAsync: ORTTestModels arithmetic.
	self assert: queue unfinishedRuns equals: {
			first.
			second }.
	second wait close.
	self assert: first isFinished.
	first wait close.
	self assertEmpty: queue unfinishedRuns
]

{ #category : 'tests - opening' }
ORTOpeningTest >> testOthersWorkWhileOneWaits [
	"The same with #onBytes:, which only stops the process that sends it."

	| turns isOver done session |
	turns := 0.
	isOver := false.
	done := Semaphore new.
	[
		[ isOver ] whileFalse: [
				1 milliSecond wait.
				turns := turns + 1 ].
		done signal ] fork.
	session := ORTSession onBytes: ORTTestModels slowToOpen.
	isOver := true.
	done wait.
	session close.
	self assert: turns > 5
]

{ #category : 'tests - opening' }
ORTOpeningTest >> testRunsAreNotDelayed [
	"A run does not wait for an opening, and an opening does not wait for a run that takes days."

	ORTSession onBytes: ORTTestModels repeatedProduct do: [ :product |
			| run opening |
			opening := self slowOpening.
			self waitUntilRunning: opening.
			(product evaluateAsync: {
					 ('steps' -> 1).
					 ('x' -> #( #( 1 ) )) }) wait.
			self deny: opening isFinished.
			run := product evaluateAsync: {
					       ('steps' -> 1000000000000).
					       ('x' -> #( #( 1 ) )) }.
			[
				opening wait close.
				self deny: run isFinished ] ensure: [
					run cancel.
					run awaitEnd ] ]
]

{ #category : 'tests - opening' }
ORTOpeningTest >> testSeveralWaiters [
	"They all get the same session, before and after the end."

	| opening sessions done |
	sessions := OrderedCollection new.
	done := Semaphore new.
	opening := self slowOpening.
	5 timesRepeat: [
			[
				sessions add: opening wait.
				done signal ] fork ].
	5 timesRepeat: [ done wait ].
	opening wait closeAfter: [ :session | sessions do: [ :each | self assert: each identicalTo: session ] ]
]

{ #category : 'tests - image' }
ORTOpeningTest >> testShutdown [
	"What happens when the image is saved. ORTRestartCheck saves a real one."

	| running waiting |
	running := self slowOpening.
	waiting := ORTSession onBytesAsync: ORTTestModels arithmetic.
	self waitUntilRunning: running.
	[
		ORTRunQueue shutDown: false.
		{
			running.
			waiting } do: [ :each |
				self assert: each isFinished.
				self assert: ((self assertCancelled: each) messageText includesSubstring: 'the image was saved') ].
		self
			should: [ ORTSession onBytes: ORTTestModels arithmetic ]
			raise: ORTRunRefusedError
			whoseDescriptionIncludes: 'saved'
			description: 'It says why' ] ensure: [ ORTRunQueue startUp: false ].
	ORTSession onBytes: ORTTestModels arithmetic do: [ :session | self assertWorks: session ]
]

{ #category : 'tests - waiting' }
ORTOpeningTest >> testTerminatedAtAnyMoment [
	"The process that waits in #onBytes:, and the one of the queue, are terminated at random moments. Each native object is released once."

	| ledger random |
	self timeLimit: 1 minute.
	random := Random seed: 7.
	ledger := ORTLedgerTable watch: [
			          200 timesRepeat: [
					          | caller other |
					          other := ORTSession onBytesAsync: ORTTestModels arithmetic.
					          caller := [ (ORTSession onBytes: ORTTestModels arithmetic) close ] forkAt: Processor activePriority - 1.
					          (Duration microSeconds: (random nextInteger: 3000)) wait.
					          (random nextInteger: 2) = 1 ifTrue: [ self terminateDispatcher ].
					          caller terminate.
					          (random nextInteger: 2) = 1 ifTrue: [ other cancel ].
					          other discard.
					          other awaitEnd ].
			          [ queue unfinishedRuns isEmpty ] whileFalse: [ 1 milliSecond wait ].
			          self collectGarbage ].
	self assertBalanced: ledger
]

{ #category : 'tests - waiting' }
ORTOpeningTest >> testTerminatedCaller [
	"The process that sends #onBytes: is terminated. Nobody else can get the session, so the opening is cancelled, and #terminate does not wait for its end."

	| ledger |
	ledger := ORTLedgerTable watch: [
			          | caller opening |
			          caller := [ ORTSession onBytes: ORTTestModels slowToOpen ] forkAt: Processor activePriority + 1.
			          opening := queue unfinishedRuns first.
			          self waitUntilRunning: opening.
			          10 milliSeconds wait.
			          caller terminate.
			          self assert: opening isCancelAsked.
			          self deny: opening isFinished.
			          self assertCancelled: opening ].
	self assertBalanced: ledger
]

{ #category : 'tests - waiting' }
ORTOpeningTest >> testTerminatedDispatcher [
	"The process of the queue can be terminated from outside. Another one takes over, and the native work goes on."

	| opening next |
	opening := self slowOpening.
	next := ORTSession onBytesAsync: ORTTestModels arithmetic.
	self waitUntilRunning: opening.
	3 timesRepeat: [
			self terminateDispatcher.
			5 milliSeconds wait ].
	opening wait close.
	next wait closeAfter: [ :session | self assertWorks: session ]
]

{ #category : 'tests - waiting' }
ORTOpeningTest >> testTerminatedWaiter [
	"The others and the opening do not see it."

	| opening waiter |
	opening := self slowOpening.
	waiter := [ opening wait ] forkAt: Processor activePriority + 1.
	self waitUntilRunning: opening.
	waiter terminate.
	self deny: opening isCancelAsked.
	opening wait close
]

{ #category : 'tests - opening' }
ORTOpeningTest >> testTheImageWorks [
	"This process counts, and runs another model, while ONNX Runtime opens one."

	ORTSession onBytes: ORTTestModels arithmetic do: [ :other |
			| opening |
			opening := self slowOpening.
			self waitUntilRunning: opening.
			5 timesRepeat: [
					10 milliSeconds wait.
					self assertWorks: other.
					self deny: opening isFinished ].
			opening wait close ]
]

{ #category : 'tests - opening' }
ORTOpeningTest >> testThreadOfEachRuntime [
	"A runtime of before, which is garbage collected, must not take the thread of the next one with it."

	| workers |
	workers := {
		           queue runtime.
		           ORTRuntime new } flatCollect: [ :each |
			           {
				           each openingQueue worker.
				           each runQueue worker } ].
	self assert: workers asIdentitySet size equals: 4.
	workers do: [ :each | self deny: each isNull ]
]

{ #category : 'tests - opening' }
ORTOpeningTest >> testTimeout [

	| opening |
	opening := self slowOpening.
	self waitUntilRunning: opening.
	self
		should: [ opening waitAtMost: 1 milliSecond ]
		raise: ORTRunTimeoutError
		whoseDescriptionIncludes: 'opening of the model'
		description: 'It says what goes on'.
	(opening waitAtMost: 1 minute) close
]

{ #category : 'tests - options' }
ORTOpeningTest >> testWrongOptions [
	"The process that sends the message gets the error, and nothing is in the queue."

	self withModelFile: [ :file |
			#( nil #all ) do: [ :each |
					self
						should: [ ORTSession onFileAsync: file options: each ]
						raise: ORTError
						whoseDescriptionIncludes: 'must be an ORTSessionOptions, not ' , each printString
						description: 'It says what is wrong'.
					self
						should: [ ORTSession onBytesAsync: ORTTestModels arithmetic options: each ]
						raise: ORTError
						whoseDescriptionIncludes: 'must be an ORTSessionOptions, not ' , each printString
						description: 'It says what is wrong' ].
			self assertEmpty: queue unfinishedRuns ]
]
