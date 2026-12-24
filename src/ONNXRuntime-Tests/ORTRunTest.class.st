"
I check the runs that go on while the image works: what they answer, who may forget or close what, and what a cancel does.

Some of my runs would take days. They end because I cancel them, which shows that the cancel reaches ONNX Runtime.

Instance variables:
- queue: the ORTRunQueue of the current runtime
"
Class {
	#name : 'ORTRunTest',
	#superclass : 'ORTTestCase',
	#instVars : [
		'queue'
	],
	#category : 'ONNXRuntime-Tests-Sessions',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Sessions'
}

{ #category : 'private' }
ORTRunTest >> assertBalanced: aLedger [

	self assertEmpty: aLedger live.
	self assertEmpty: aLedger wrongReleases
]

{ #category : 'private' }
ORTRunTest >> collectGarbage [

	3 timesRepeat: [
			Smalltalk garbageCollect.
			20 milliSeconds wait ]
]

{ #category : 'private' }
ORTRunTest >> endlessProduct [
	"It takes days."

	^ self productOf: 1000000000000
]

{ #category : 'private' }
ORTRunTest >> matrix [

	^ (1 to: 32) collect: [ :row | (1 to: 32) collect: [ :column | row * 7 + (column * 3) \\ 11 - 5 / 20 ] ]
]

{ #category : 'private' }
ORTRunTest >> productOf: aCount [
	"As many steps as asked, one after the other. ONNX Runtime can stop between two of them."

	^ {
		  ('steps' -> aCount).
		  ('x' -> self matrix) }
]

{ #category : 'private' }
ORTRunTest >> rows [

	^ {
		  ('a' -> #( #( 1 2 ) )).
		  ('b' -> #( #( 1 2 ) )) }
]

{ #category : 'private' }
ORTRunTest >> runOfForgottenSquares [
	"In a method of its own, so that nothing on the stack keeps the session and the input."

	^ (ORTSession onBytes: ORTTestModels squares) runAsync:
		  { ('X' -> (ORTTensor from: #( #( 1 2 ) #( 3 4 ) #( 5 6 ) ) type: #float)) }
]

{ #category : 'running' }
ORTRunTest >> setUp [

	super setUp.
	queue := self needLibrary runQueue
]

{ #category : 'private' }
ORTRunTest >> squaresInput [

	^ #( #( 1 2 ) #( 3 4 ) #( 5 6 ) )
]

{ #category : 'private' }
ORTRunTest >> sumOfRows [

	^ #( #( 2.0 4.0 ) )
]

{ #category : 'running' }
ORTRunTest >> tearDown [
	"A test that failed must not leave a run that takes days."

	queue ifNotNil: [
			(queue cancelAllBecause: 'the test is over') do: [ :each | each awaitEnd ].
			queue capacity: 16 ].
	super tearDown
]

{ #category : 'private' }
ORTRunTest >> terminateDispatcher [
	"As the process browser does."

	(queue instVarNamed: #dispatcher) ifNotNil: [ :process | process terminate ]
]

{ #category : 'tests - cancelling' }
ORTRunTest >> testCancelAfterTheEnd [
	"The result stays."

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			| run |
			run := session evaluateAsync: self rows.
			run wait.
			self deny: run cancel.
			self assert: (run wait at: 'sum') equals: self sumOfRows.
			self assert: run state equals: #completed ]
]

{ #category : 'tests - cancelling' }
ORTRunTest >> testCancelBeforeTheStart [
	"The run leaves the queue at once, although the one before it goes on."

	| ledger |
	ledger := ORTLedgerTable watch: [
			          self withProducts: [ :session |
					          | first second |
					          first := session evaluateAsync: self endlessProduct.
					          second := session runAsync: {
							                    ('steps' -> (ORTTensor from: 1 type: #int64)).
							                    ('x' -> (ORTTensor from: #( #( 1 ) ) type: #float)) }.
					          self assert: second cancel.
					          self assert: second isFinished.
					          self assert: queue unfinishedRuns equals: { first }.
					          [
						          second wait.
						          self fail: 'It was cancelled' ]
						          on: ORTRunCancelledError
						          do: [ :error |
								          self deny: error hasStarted.
								          self assert: error runtimeError isNil.
								          self assert: (error messageText includesSubstring: 'before it started') ].
					          first cancel ].
			          self collectGarbage ].
	self assertBalanced: ledger.
	self assert: (ledger calls occurrencesOf: 'Run') <= 1
]

{ #category : 'tests - cancelling' }
ORTRunTest >> testCancelBetweenTheWorkAndTheEnd [
	"ONNX Runtime has the result, and nobody read it yet, because this process holds the mutex of the runtime. The cancel wins, and the result is released."

	| ledger |
	ledger := ORTLedgerTable watch: [
			          self withProducts: [ :session |
					          | run |
					          run := session evaluateAsync: (self productOf: 20000).
					          self waitUntilRunning: run.
					          ORTRuntime current critical: [
							          (run instVarNamed: #call) wait.
							          self assert: run cancel.
							          self assert: run state equals: #running ].
					          [
						          run wait.
						          self fail: 'It was cancelled' ]
						          on: ORTRunCancelledError
						          do: [ :error |
								          self assert: error hasStarted.
								          self assert: error runtimeError isNil ] ] ].
	self assertBalanced: ledger.
	self assert: (ledger calls occurrencesOf: 'ReleaseValue') equals: 3
]

{ #category : 'tests - cancelling' }
ORTRunTest >> testCancelDuringTheRun [
	"The run would take days. ONNX Runtime says that it gave up, and the session then gives the right answer."

	| ledger |
	ledger := ORTLedgerTable watch: [
			          self withProducts: [ :session |
					          | expected run |
					          expected := session evaluate: (self productOf: 100).
					          run := session evaluateAsync: self endlessProduct.
					          self waitUntilRunning: run.
					          20 milliSeconds wait.
					          self assert: run cancel.
					          "Again, while ONNX Runtime may still work or not."
					          self assert: run cancel.
					          [
						          run wait.
						          self fail: 'It was cancelled' ]
						          on: ORTRunCancelledError
						          do: [ :error |
								          self assert: error hasStarted.
								          self assert: error runtimeError function equals: 'Run'.
								          self assert: (error runtimeError messageText includesSubstring: 'terminate flag') ].
					          self assert: run state equals: #cancelled.
					          self assert: run cancel.
					          self assert: (session evaluateAsync: (self productOf: 100)) wait equals: expected.
					          self assert: (session evaluate: (self productOf: 100)) equals: expected ] ].
	self assertBalanced: ledger.
	self assert: ledger releasesElsewhere equals: 0
]

{ #category : 'tests - cancelling' }
ORTRunTest >> testCancelInsideAnOperator [
	"ONNX Runtime looks at a cancel between two operators only. The multiplication of this model goes on to its end, and the image works meanwhile. Then the run is cancelled, although nothing went wrong in it."

	ORTSession onBytes: ORTTestModels singleProduct do: [ :session |
			| run |
			run := session evaluateAsync: { ('shape' -> #( 4000 4000 )) }.
			self waitUntilRunning: run.
			self assert: run cancel.
			self should: [ run wait ] raise: ORTRunCancelledError.
			self assert: ((session evaluateAsync: { ('shape' -> #( 100 100 )) }) wait at: 'largest') equals: 100.0 ]
]

{ #category : 'tests - ownership' }
ORTRunTest >> testClosingDuringTheRun [
	"The session and the input are closed at once for everybody, and their memory is released once, when the run is over."

	| ledger |
	ledger := ORTLedgerTable watch: [
			          | session steps matrix run |
			          session := ORTSession onBytes: ORTTestModels repeatedProduct.
			          steps := ORTTensor from: 5000 type: #int64.
			          matrix := ORTTensor from: self matrix type: #float.
			          run := session runAsync: {
					                 ('steps' -> steps).
					                 ('x' -> matrix) }.
			          self waitUntilRunning: run.
			          {
				          session.
				          steps.
				          matrix } do: [ :each |
					          each close.
					          self assert: each isClosed.
					          self should: [ each close ] raise: ORTClosedError ].
			          self should: [ matrix values ] raise: ORTClosedError.
			          self collectGarbage.
			          self assert: (run wait at: 'y') shape equals: #( 32 32 ).
			          self withProducts: [ :other |
				          self assert: (run wait at: 'y') asPharoValue equals: ((other evaluate: (self productOf: 5000)) at: 'y') ].
			          run discard ].
	self assertBalanced: ledger.
	self assert: ledger releasesElsewhere equals: 0
]

{ #category : 'tests - ownership' }
ORTRunTest >> testCompositeInputClosedDuringTheRun [

	| ledger |
	ledger := ORTLedgerTable watch: [
			          self withProducts: [ :products |
					          ORTSession onBytes: ORTTestModels sequences do: [ :session |
							          | first sequence run |
							          first := products evaluateAsync: self endlessProduct.
							          sequence := ORTSequence from: #( #( 1 2 ) #( 3 ) ) type: #float.
							          run := session runAsync: { ('tensors' -> sequence) }.
							          sequence close.
							          first cancel.
							          self assert: (run wait at: 'same') asPharoValue equals: #( #( 1.0 2.0 ) #( 3.0 ) ).
							          run discard ] ] ].
	self assertBalanced: ledger.
	self assert: ledger releasesElsewhere equals: 0
]

{ #category : 'tests - cancelling' }
ORTRunTest >> testDiscard [
	"Before the start, during the run and after the end."

	| ledger |
	ledger := ORTLedgerTable watch: [
			          self withProducts: [ :session |
					          ORTTensor from: self matrix type: #float do: [ :matrix |
							          ORTTensor from: 10 type: #int64 do: [ :steps |
									          | inputs done running queued |
									          inputs := {
										                    ('steps' -> steps).
										                    ('x' -> matrix) }.
									          done := session runAsync: inputs.
									          done wait.
									          running := session evaluateAsync: self endlessProduct.
									          queued := session runAsync: inputs.
									          self waitUntilRunning: running.
									          2 timesRepeat: [
											          done discard.
											          running discard.
											          queued discard ].
									          self assert: (done wait at: 'y') isClosed.
									          self should: [ running wait ] raise: ORTRunCancelledError.
									          self should: [ queued wait ] raise: ORTRunCancelledError ] ] ] ].
	self assertBalanced: ledger.
	self assert: ledger releasesElsewhere equals: 0
]

{ #category : 'tests - errors' }
ORTRunTest >> testErrorInAnOutput [
	"ONNX Runtime did its work, and one of the results cannot be read. All of them are released."

	| ledger |
	ledger := ORTLedgerTable watch: [
			          ORTSession onBytes: ORTTestModels brokenStrings do: [ :session |
					          | run |
					          run := session evaluateAsync: { ('scores' -> #( #( 1 2 ) )) }.
					          self should: [ run wait ] raise: ORTInvalidStringError.
					          self assert: run state equals: #failed ] ].
	self assertBalanced: ledger.
	self assert: ledger releasesElsewhere equals: 0
]

{ #category : 'tests - errors' }
ORTRunTest >> testErrorReachesEveryWaiter [
	"The same function, code and message as without the queue, and an error for each one."

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			| wrong expected run errors |
			wrong := {
				         ('a' -> #( #( 1 2 ) )).
				         ('b' -> #( 1 2 3 )) }.
			expected := [ session evaluate: wrong ]
				            on: ORTStatusError
				            do: [ :error | error ].
			run := session evaluateAsync: wrong.
			errors := (1 to: 3) collect: [ :each |
					          [ run wait ]
						          on: ORTStatusError
						          do: [ :error | error ] ].
			errors do: [ :each |
					self assert: each function equals: 'Run'.
					self assert: each code equals: expected code.
					self assert: each messageText equals: expected messageText ].
			self assert: errors asIdentitySet size equals: 3.
			self assert: run state equals: #failed.
			self deny: run cancel.
			"The next run is as if nothing had happened."
			self assert: ((session evaluateAsync: self rows) wait at: 'sum') equals: self sumOfRows ]
]

{ #category : 'tests - errors' }
ORTRunTest >> testFailureOfEachCall [
	"Make the first native call fail, then the second one, and so on until all goes well. The runs answer a tensor, a sequence, maps and an optional value."

	{
		[ :session | (session evaluateAsync: { ('x' -> #( #( 1 2 ) )) }) wait ].
		[ :session |
			ORTTensor
				from: #( #( 1 2 ) )
				type: #float
				do: [ :tensor | (session runAsync: { ('x' -> tensor) }) wait do: [ :each | each close ] ] ] } do: [ :block |
			| ledger number |
			number := 0.
			[
				number := number + 1.
				ledger := ORTLedgerTable
					          watch: [
							          [ ORTSession onBytes: ORTTestModels otherOutputs do: block ]
								          on: ORTStatusError
								          do: [ :error | self assert: (error messageText includesSubstring: 'made to fail') ] ]
					          failingAt: number.
				self assertBalanced: ledger.
				self assert: ledger releasesElsewhere equals: 0.
				ledger callFailed ] whileTrue.
			self assert: number > 20 ]
]

{ #category : 'tests - queue' }
ORTRunTest >> testFinalizerIsNotSkipped [
	"A process is terminated while it gives a finalizer to an object, and another process uses the registry of Pharo. The object has its finalizer all the same."

	| owner handle isOver isTerminated waiter |
	owner := Object new.
	handle := ORTHandle new
		          runtime: queue runtime
		          address: nil
		          releaser: 'ReleaseValue'
		          description: 'tensor';
		          yourself.
	isOver := Semaphore new.
	isTerminated := Semaphore new.
	[ FinalizationRegistry default protected: [ isOver wait ] ] forkAt: Processor activePriority + 1.
	waiter := [ [ ] ensure: [ handle releaseAfter: owner ] ] forkAt: Processor activePriority + 1.
	[
		waiter terminate.
		isTerminated signal ] forkAt: Processor activePriority + 1.
	isOver signal.
	self deny: (isTerminated waitTimeoutSeconds: 5).
	self assert: (FinalizationRegistry default includes: owner)
]

{ #category : 'tests - ownership' }
ORTRunTest >> testForgottenReferences [
	"The test of ONNX Runtime 1.32.0 for the lifetime of the inputs, the options and the session of a run, with its model, its inputs and its answers. Another run comes first, so that everything is forgotten before this one starts.
	https://github.com/microsoft/onnxruntime/blob/v1.32.0/onnxruntime/test/python/onnxruntime_test_python.py"

	| ledger |
	ledger := ORTLedgerTable watch: [
			          self withProducts: [ :products |
					          | first run |
					          first := products evaluateAsync: self endlessProduct.
					          run := self runOfForgottenSquares.
					          self collectGarbage.
					          self assert: run state equals: #queued.
					          first cancel.
					          run wait do: [ :each |
							          self assert: each shape equals: #( 3 2 ).
							          self assert: each values equals: #( 1.0 4.0 9.0 16.0 25.0 36.0 ).
							          each close ].
					          run := nil ].
			          self collectGarbage ].
	self assertBalanced: ledger
]

{ #category : 'tests - ownership' }
ORTRunTest >> testForgottenRun [
	"Nobody waits for it. It works to its end, and the garbage collector releases what it answered."

	| ledger |
	ledger := ORTLedgerTable watch: [
			          5 timesRepeat: [ self runOfForgottenSquares ].
			          [ queue unfinishedRuns isEmpty ] whileFalse: [ 1 milliSecond wait ].
			          self collectGarbage ].
	self assert: (ledger calls occurrencesOf: 'Run') equals: 5.
	self assertBalanced: ledger
]

{ #category : 'tests - queue' }
ORTRunTest >> testFullQueue [
	"Nothing is left of a run that was refused. A cancel makes room."

	| ledger |
	ledger := ORTLedgerTable watch: [
			          self withProducts: [ :session |
					          | first second |
					          queue capacity: 2.
					          first := session evaluateAsync: self endlessProduct.
					          second := session evaluateAsync: (self productOf: 1).
					          self assert: queue size equals: 2.
					          self
						          should: [ session evaluateAsync: (self productOf: 1) ]
						          raise: ORTRunRefusedError
						          whoseDescriptionIncludes: '2 runs'
						          description: 'It says why'.
					          self assert: queue size equals: 2.
					          second cancel.
					          second := session evaluateAsync: (self productOf: 1).
					          first cancel.
					          second wait.
					          "There is room as soon as somebody knows the result."
					          queue capacity: 1.
					          10 timesRepeat: [ (session evaluateAsync: (self productOf: 1)) wait ] ] ].
	self assertBalanced: ledger.
	self assert: ledger releasesElsewhere equals: 0
]

{ #category : 'tests - results' }
ORTRunTest >> testInputsAreReadBeforeTheAnswer [
	"The caller changes the arrays, and the native value of another run is closed, before either of them starts."

	self withProducts: [ :products |
			ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
					| first row fromArrays tensor fromTensor |
					first := products evaluateAsync: self endlessProduct.
					row := Array with: 1 with: 2.
					fromArrays := session evaluateAsync: {
							              ('a' -> { row }).
							              ('b' -> { row }) }.
					row at: 1 put: 100.
					tensor := ORTTensor from: #( #( 1 2 ) ) type: #float.
					fromTensor := session runAsync: {
							              ('a' -> tensor).
							              ('b' -> tensor) }.
					tensor close.
					self assert: tensor isClosed.
					self assert: fromArrays state equals: #queued.
					first cancel.
					self assert: (fromArrays wait at: 'sum') equals: self sumOfRows.
					self assert: (fromTensor wait at: 'sum') asPharoValue equals: self sumOfRows.
					fromTensor discard ] ]
]

{ #category : 'tests - waiting' }
ORTRunTest >> testLongResultStopsNobody [
	"The arrays of a large result are made without the mutex of the runtime. So a process that cancels a run, or asks for one, does not wait for them."

	ORTSession onBytes: ORTTestModels repeatedProduct do: [ :session |
			| run mutex looks locked |
			mutex := ORTRuntime current instVarNamed: #mutex.
			looks := locked := 0.
			run := session evaluateAsync: {
					       ('steps' -> 0).
					       ('x' -> (Array new: 1500 withAll: (Array new: 1500 withAll: 0.5))) }.
			[ run isFinished or: [ (run instVarNamed: #values) isNotNil ] ] whileFalse: [ 1 milliSecond wait ].
			[ run isFinished ] whileFalse: [
					looks := looks + 1.
					mutex tryEnterCritical: [ ] ifLocked: [ locked := locked + 1 ].
					1 milliSecond wait ].
			self assert: (run wait at: 'y') size equals: 1500.
			self assert: looks > 10.
			self assert: locked * 4 < looks ]
]

{ #category : 'tests - queue' }
ORTRunTest >> testMutexIsNotSkipped [
	"A process is terminated in an unwind block, while it waits for the mutex. The block of the mutex is evaluated all the same."

	| mutex isOver isDone isTerminated waiter |
	mutex := ORTMutex new.
	isOver := Semaphore new.
	isTerminated := Semaphore new.
	isDone := false.
	[ mutex critical: [ isOver wait ] ] forkAt: Processor activePriority + 1.
	waiter := [ [ ] ensure: [ mutex critical: [ isDone := true ] ] ] forkAt: Processor activePriority + 1.
	[
		waiter terminate.
		isTerminated signal ] forkAt: Processor activePriority + 1.
	self deny: isDone.
	isOver signal.
	self deny: (isTerminated waitTimeoutSeconds: 5).
	self assert: isDone
]

{ #category : 'tests - results' }
ORTRunTest >> testNativeValues [
	"An absent value is an input like the others."

	ORTSession onBytes: ORTTestModels optionals do: [ :session |
			ORTSequence from: #( #( 1 ) #( 2 3 ) ) type: #float do: [ :several |
					| results |
					results := (session runAsync: {
							            ('pair' -> nil).
							            ('several' -> several) }) wait.
					self assert: (results at: 'samePair') isAbsent.
					self assert: (results at: 'sameSeveral') asPharoValue equals: #( #( 1.0 ) #( 2.0 3.0 ) ).
					results do: [ :each | each close ] ] ]
]

{ #category : 'tests - queue' }
ORTRunTest >> testNothingIsLeftWithoutRuns [
	"No process waits for a run that may never come, and nothing keeps the queue."

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session | (session evaluateAsync: self rows) wait ].
	10 milliSeconds wait.
	self assert: (queue instVarNamed: #dispatcher) isNil.
	self deny: (ORTRunQueue busyQueues includes: queue)
]

{ #category : 'tests - results' }
ORTRunTest >> testOrder [
	"The runs start in the order in which they came, also those of two sessions."

	self withProducts: [ :products |
			ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
					| first second third |
					first := products evaluateAsync: (self productOf: 200).
					second := session evaluateAsync: self rows.
					third := products evaluateAsync: (self productOf: 1).
					self assert: queue unfinishedRuns equals: {
							first.
							second.
							third }.
					second wait.
					self assert: first isFinished.
					third wait.
					self assertEmpty: queue unfinishedRuns ] ]
]

{ #category : 'tests - cancelling' }
ORTRunTest >> testRaces [
	"The end of a run, a cancel, a wait that is too short, a failure and a close, in any order. Every run ends once, and nothing is left."

	| races ledger |
	self timeLimit: 2 minutes.
	races := ORTRunRaces new.
	ledger := ORTLedgerTable watch: [
			          1 to: 100 do: [ :seed | races playWith: seed ].
			          races problems ifEmpty: [ self collectGarbage ] ].
	self assertEmpty: races problems.
	self assertBalanced: ledger.
	self assertEmpty: queue unfinishedRuns.
	"Each way to end was there."
	#( 'completed' 'failed' 'cancelled before the start' 'cancelled during the work' ) do: [ :each |
		self assert: (races outcomes includes: each) ]
]

{ #category : 'tests - image' }
ORTRunTest >> testRunOfAnotherProcess [
	"A run that no shutdown ended, in an image that was started again. The thread that would have ended it does not exist any more, so nobody waits for it."

	| runtime run |
	runtime := ORTRuntime new.
	runtime instVarNamed: #workingSession put: Object new.
	run := ORTRun new
		       frame: (ORTRunFrame new
				        runtime: runtime session: nil;
				        yourself)
		       answersNativeValues: false;
		       yourself.
	self assert: (run submitHolding: #(  )) isNil.
	self assert: (ORTRunQueue busyQueues includes: runtime runQueue).
	ORTRunQueue startUp: true.
	self assertEmpty: ORTRunQueue busyQueues.
	self
		should: [ run waitAtMost: 1 second ]
		raise: ORTRunCancelledError
		whoseDescriptionIncludes: 'started again'
		description: 'It says why'
]

{ #category : 'tests - results' }
ORTRunTest >> testSameAsSynchronous [
	"A tensor, a sequence, maps, an optional value and strings."

	{
		(ORTTestModels arithmetic -> self rows).
		(ORTTestModels otherOutputs -> { ('x' -> #( #( 1 2 ) )) }).
		(ORTTestModels scoresByClass -> { ('scores' -> #( #( 0.25 0.75 ) #( 1 0 ) )) }).
		(ORTTestModels sequenceOfStrings -> { ('texts' -> #( #( 'a' 'b' ) #( 'c' ) )) }).
		(ORTTestModels optionals -> {
			 ('pair' -> nil).
			 ('several' -> #( #( 1 ) #( 2 3 ) )) }) } do: [ :each |
			ORTSession onBytes: each key do: [ :session |
					| run |
					run := session evaluateAsync: each value.
					self assert: run wait equals: (session evaluate: each value).
					self assert: run state equals: #completed ] ]
]

{ #category : 'tests - waiting' }
ORTRunTest >> testSeveralObservers [
	"They all get the same dictionary, before and after the end."

	self withProducts: [ :session |
			| run answers done |
			answers := OrderedCollection new.
			done := Semaphore new.
			run := session evaluateAsync: (self productOf: 2000).
			5 timesRepeat: [
					[
						answers add: run wait.
						done signal ] fork ].
			5 timesRepeat: [ done wait ].
			answers do: [ :each | self assert: each identicalTo: run wait ].
			self assert: answers size equals: 5 ]
]

{ #category : 'tests - image' }
ORTRunTest >> testShutdown [
	"What happens when the image is saved. ORTRestartCheck saves a real one."

	self withProducts: [ :session |
			| running waiting |
			running := session evaluateAsync: self endlessProduct.
			waiting := session evaluateAsync: (self productOf: 1).
			self waitUntilRunning: running.
			[
				ORTRunQueue shutDown: false.
				self assert: running state equals: #cancelled.
				self assert: waiting state equals: #cancelled.
				self
					should: [ running wait ]
					raise: ORTRunCancelledError
					whoseDescriptionIncludes: 'saved'
					description: 'It says why'.
				self
					should: [ session evaluateAsync: (self productOf: 1) ]
					raise: ORTRunRefusedError
					whoseDescriptionIncludes: 'saved'
					description: 'It says why' ] ensure: [ ORTRunQueue startUp: false ].
			self assert: (session evaluateAsync: (self productOf: 1)) wait equals: (session evaluate: (self productOf: 1)) ]
]

{ #category : 'tests - results' }
ORTRunTest >> testSomeOutputs [

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			self assert: (session evaluateAsync: self rows outputs: #( 'product' )) wait keys asArray equals: #( 'product' ).
			self
				assert: ((session evaluateAsync: self rows outputs: #( 'product' 'sum' )) waitAtMost: 1 minute) keys asArray
				equals: #( 'product' 'sum' ) ]
]

{ #category : 'tests - waiting' }
ORTRunTest >> testTerminatedAsker [
	"A process that asks for runs is terminated at any moment. A run that is in the queue holds its inputs then, and nothing is left of the others."

	| ledger random |
	self timeLimit: 1 minute.
	random := Random seed: 7.
	ledger := ORTLedgerTable watch: [
			          self withProducts: [ :session |
					          | first |
					          first := session evaluateAsync: self endlessProduct.
					          300 timesRepeat: [
							          | asker |
							          asker := [
								                   [
									                   (session evaluateAsync: {
											                    ('steps' -> 1).
											                    ('x' -> #( #( 1 ) )) }) cancel ] repeat ] forkAt: Processor activePriority - 1.
							          (Duration microSeconds: (random nextInteger: 3000)) wait.
							          asker terminate.
							          (queue unfinishedRuns copyWithout: first) do: [ :each |
									          self assert: (each instVarNamed: #handles) size equals: 3.
									          each cancel ] ].
					          self assert: queue unfinishedRuns equals: { first }.
					          first cancel ].
			          self collectGarbage ].
	self assertBalanced: ledger
]

{ #category : 'tests - waiting' }
ORTRunTest >> testTerminatedDispatcher [
	"The process of the queue can be terminated from outside, as a test runner does at the end of a test. Another one takes over, and the native work goes on."

	self withProducts: [ :session |
			| run next |
			run := session evaluateAsync: (self productOf: 20000).
			next := session evaluateAsync: (self productOf: 1).
			self waitUntilRunning: run.
			3 timesRepeat: [
					self terminateDispatcher.
					5 milliSeconds wait ].
			self assert: run wait equals: (session evaluate: (self productOf: 20000)).
			self assert: next wait equals: (session evaluate: (self productOf: 1)) ]
]

{ #category : 'tests - waiting' }
ORTRunTest >> testTerminatedDispatcherWhileItReads [
	"The process of the queue is terminated again and again, at any moment. Each run still gives its answer, and each native value is released once."

	| ledger random |
	self timeLimit: 1 minute.
	random := Random seed: 7.
	queue capacity: 40.
	ledger := ORTLedgerTable watch: [
			          ORTSession onBytes: ORTTestModels squares do: [ :session |
					          20 timesRepeat: [
							          | runs |
							          runs := (1 to: 40) collect: [ :index |
									                  index even
										                  ifTrue: [ session evaluateAsync: { ('X' -> self squaresInput) } ]
										                  ifFalse: [
										                  ORTTensor from: self squaresInput type: #float do: [ :tensor | session runAsync: { ('X' -> tensor) } ] ] ].
							          6 timesRepeat: [
									          (Duration microSeconds: (random nextInteger: 3000)) wait.
									          self terminateDispatcher ].
							          runs withIndexDo: [ :run :index |
									          | answer |
									          answer := (run waitAtMost: 20 seconds) at: 'Y'.
									          index even ifFalse: [ answer := answer asPharoValue ].
									          self assert: answer equals: #( #( 1.0 4.0 ) #( 9.0 16.0 ) #( 25.0 36.0 ) ).
									          run discard ] ] ].
			          self collectGarbage ].
	self assertBalanced: ledger
]

{ #category : 'tests - waiting' }
ORTRunTest >> testTerminatedWaiter [
	"The others and the run do not see it."

	self withProducts: [ :session |
			| run answers done processes |
			answers := OrderedCollection new.
			done := Semaphore new.
			run := session evaluateAsync: (self productOf: 20000).
			self waitUntilRunning: run.
			processes := (1 to: 4) collect: [ :each |
					             [
						             answers add: run wait.
						             done signal ] fork ].
			Processor yield.
			processes first terminate.
			processes third terminate.
			self collectGarbage.
			2 timesRepeat: [ done wait ].
			self assert: answers asArray equals: {
					run wait.
					run wait }.
			self assert: run wait equals: (session evaluate: (self productOf: 20000)) ]
]

{ #category : 'tests - waiting' }
ORTRunTest >> testTheImageWorks [
	"This process counts while ONNX Runtime works."

	self withProducts: [ :session |
			| run turns |
			turns := 0.
			run := session evaluateAsync: self endlessProduct.
			self waitUntilRunning: run.
			10 timesRepeat: [
					10 milliSeconds wait.
					self deny: run isFinished.
					self assert: session metadata graphName equals: 'repeated_product'.
					turns := turns + 1 ].
			self assert: turns equals: 10.
			run cancel ]
]

{ #category : 'tests - waiting' }
ORTRunTest >> testTimeout [
	"The run goes on, and ends only because it is cancelled."

	self withProducts: [ :session |
			| run |
			run := session evaluateAsync: self endlessProduct.
			self waitUntilRunning: run.
			self should: [ run waitAtMost: 20 milliSeconds ] raise: ORTRunTimeoutError.
			self assert: (run waitAtMost: 20 milliSeconds ifTimedOut: [ run state ]) equals: #running.
			self assert: run cancel.
			self should: [ run waitAtMost: 1 minute ] raise: ORTRunCancelledError.
			self should: [ run waitAtMost: 0 seconds ] raise: ORTRunCancelledError ]
]

{ #category : 'tests - errors' }
ORTRunTest >> testWrongInputsAreRefusedAtOnce [

	| session closed |
	session := ORTSession onBytes: ORTTestModels arithmetic.
	closed := ORTTensor from: #( #( 1 2 ) ) type: #float.
	closed close.
	self should: [ session evaluateAsync: { ('a' -> #( #( 1 2 ) )) } ] raise: ORTInvalidValueError.
	self should: [ session evaluateAsync: self rows outputs: #( 'missing' ) ] raise: ORTInvalidValueError.
	self
		should: [
				session runAsync: {
						('a' -> closed).
						('b' -> closed) } ]
		raise: ORTClosedError.
	session close.
	self should: [ session evaluateAsync: self rows ] raise: ORTClosedError.
	self assertEmpty: queue unfinishedRuns
]

{ #category : 'private' }
ORTRunTest >> waitUntilRunning: aRun [

	[ aRun state = #queued ] whileTrue: [ 1 milliSecond wait ].
	self assert: aRun state equals: #running
]

{ #category : 'private' }
ORTRunTest >> withProducts: aBlock [
	"Evaluate the block with a session that uses one processor."

	^ (ORTSession onBytes: ORTTestModels repeatedProduct options: (ORTSessionOptions new
			    intraOpThreads: 1;
			    yourself)) closeAfter: aBlock
]
