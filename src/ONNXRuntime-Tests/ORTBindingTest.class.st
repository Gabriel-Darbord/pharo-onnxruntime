"
I exercise CPU binding with both runtime allocation and reusable output buffers.

Example:

	ORTBindingTest suite run
"
Class {
	#name : 'ORTBindingTest',
	#superclass : 'ORTTestCase',
	#category : 'ONNXRuntime-Tests-Tests',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Tests'
}

{ #category : 'private' }
ORTBindingTest >> addressOf: tensor [

	^ tensor withAddress: [ :address :library | (tensor elementType dataOf: address of: library) asInteger ]
]

{ #category : 'private' }
ORTBindingTest >> cancel: run withWaiter: aBlock [
	"Give the waiter priority so that it can use the input as soon as the run wakes it."

	| outcome |
	outcome := SharedQueue new.
	[
		outcome nextPut: (aBlock
				 on: Error
				 do: [ :error | error ]) ] forkAt: Processor activePriority + 1.
	self assert: run cancel.
	self assert: outcome next equals: #( 4 5 ).
	self deny: run hasStarted.
	self assert: run state equals: #cancelled
]

{ #category : 'private' }
ORTBindingTest >> changeKeyOf: result [

	| key |
	key := result keys first.
	result removeKey: key.
	key at: 1 put: $Z
]

{ #category : 'private' }
ORTBindingTest >> checkBusy: io input: x output: y [

	self should: [ io clearInputs ] raise: ORTInvalidValueError.
	self should: [ io evaluateAsync ] raise: ORTInvalidValueError.
	self should: [ x refill: x values ] raise: ORTInvalidValueError.
	self should: [ y values ] raise: ORTInvalidValueError.
	self should: [ y refill: x values ] raise: ORTInvalidValueError
]

{ #category : 'private' }
ORTBindingTest >> checkDirectOutput: model mixed: mixed [

	ORTSession onBytes: model do: [ :session |
			ORTTensor from: #( #( 2 3 ) ) type: #float do: [ :x |
					ORTTensor from: #( #( -9 -9 ) ) type: #float do: [ :y |
							session binding closeAfter: [ :io |
									| address expected |
									address := self addressOf: y.
									io
										bindInput: 'X' to: x;
										bindOutput: 'X' to: y.
									mixed ifTrue: [ io bindOutput: 'Y' ].
									expected := session evaluate: { ('X' -> x asPharoValue) }.
									self assert: io evaluate equals: expected.
									self assert: y values equals: #( 2 3 ).
									x refill: #( 4 5 ).
									expected := session evaluate: { ('X' -> x asPharoValue) }.
									self assert: io evaluateAsync wait equals: expected.
									self assert: y values equals: #( 4 5 ).
									self assert: (self addressOf: y) equals: address ] ] ] ]
]

{ #category : 'private' }
ORTBindingTest >> checkIdentity: row [

	| type shape bytes |
	type := (ORTElementType code: row first) name.
	shape := row second.
	bytes := row third asByteArray.
	ORTSession onBytes: row fourth base64Decoded do: [ :session |
			ORTTensor
				fromBytes: bytes
				shape: shape
				type: type
				do: [ :x |
						ORTTensor
							fromBytes: (ByteArray new: bytes size)
							shape: shape
							type: type
							do: [ :y |
									session binding closeAfter: [ :io |
											io
												bindInput: 'X' to: x;
												bindOutput: 'Y' to: y.
											self assert: (io evaluate at: 'Y') equals: x asPharoValue.
											self assert: y bytes equals: bytes.
											io rebindOutput: 'Y' to: nil.
											self assert: (io evaluate at: 'Y') equals: x asPharoValue ] ] ] ]
]

{ #category : 'private' }
ORTBindingTest >> checkReservation: sumFirst background: background [

	self withSumFirst: sumFirst do: [ :io :x :sum :product |
			io evaluate.
			self assert: product values equals: #( 1 4 ).
			x refill: #( 3 4 ).
			sum close.
			self
				should: [
						background
							ifTrue: [ io evaluateAsync ]
							ifFalse: [ io evaluate ] ]
				raise: ORTClosedError.
			self should: [ product values ] raise: ORTInvalidValueError.
			io rebindOutput: 'sum' to: nil.
			self assert: (io evaluate at: 'product') equals: #( #( 9 16 ) ) ]
]

{ #category : 'benchmarking' }
ORTBindingTest >> measure: count [

	| ordinary bound reference result |
	reference := Array new: count.
	ordinary := self measure: count using: [ :record |
			            ORTSession onBytes: ORTTestModels squares do: [ :session |
					            record value: [ :i |
							            | row |
							            row := {
								                   {
									                   i.
									                   2 }.
								                   #( 3 4 ).
								                   #( 5 6 ) }.
							            reference at: i put: (session evaluate: { ('X' -> row) }) ] ] ].
	bound := self
		         measure: count
		         using: [ :record |
				         self withSquares: [ :io :x :y |
						         | input output |
						         input := self addressOf: x.
						         output := self addressOf: y.
						         record value: [ :i |
								         x refill: {
										         i.
										         2.
										         3.
										         4.
										         5.
										         6 }.
								         result := io evaluate ].
						         self assert: input equals: (self addressOf: x).
						         self assert: output equals: (self addressOf: y) ] ]
		         checking: [ :i |
				         self assert: result equals: (reference at: i).
				         self assert: (result at: 'Y') first first equals: i ].
	^ {
		  ordinary.
		  bound }
]

{ #category : 'benchmarking' }
ORTBindingTest >> measure: count using: setup [

	^ self measure: count using: setup checking: [ :i |  ]
]

{ #category : 'benchmarking' }
ORTBindingTest >> measure: count using: setup checking: verify [

	| times peak ledger memory |
	times := Array new: count.
	memory := ORTProcessMemory new.
	peak := memory residentBytes.
	ledger := ORTLedgerTable watch: [
			          setup value: [ :predict |
					          1 to: count do: [ :i |
							          | start |
							          start := Time microsecondClockValue.
							          predict value: i.
							          times at: i put: Time microsecondClockValue - start.
							          verify value: i.
							          i \\ 100 = 0 ifTrue: [ peak := peak max: memory residentBytes ] ] ] ].
	self assertEmpty: ledger live.
	self assertEmpty: ledger wrongReleases.
	^ {
		  (times sorted at: (count // 2 max: 1)).
		  peak.
		  (#( 'CreateTensorAsOrtValue' 'Run' 'ReleaseValue' 'CreateIoBinding' 'RunWithBinding' 'ReleaseIoBinding' 'BindInput'
		      'BindOutput' ) collect: [ :each | each -> (ledger calls occurrencesOf: each) ]) }
]

{ #category : 'running' }
ORTBindingTest >> setUp [

	super setUp.
	self needLibrary
]

{ #category : 'tests - outputs' }
ORTBindingTest >> testAllocatedResultKeysBelongToCaller [

	self withSquares: [ :io :x :y |
			io rebindOutput: 'Y' to: nil.
			self changeKeyOf: io evaluateAsync wait.
			self assert: (io evaluate at: 'Y') equals: #( #( 1 4 ) #( 9 16 ) #( 25 36 ) ) ]
]

{ #category : 'tests' }
ORTBindingTest >> testBadBuffers [

	self withSquares: [ :io :x :y |
			#( string float double ) with: #( #( 'a' ) #( 1 2 ) #( #( 1 2 ) #( 3 4 ) #( 5 6 ) ) ) do: [ :type :data |
					ORTTensor from: data type: type do: [ :bad |
							self should: [ io rebindInput: 'X' to: bad ] raise: ORTInvalidValueError.
							self should: [ io rebindOutput: 'Y' to: bad ] raise: ORTInvalidValueError ] ].
			ORTLibrary path: self needLibrary library file.
			ORTTensor
				fromArray: (1 to: 6)
				shape: #( 3 2 )
				type: #float
				do: [ :other |
						self should: [ io rebindInput: 'X' to: other ] raise: ORTInvalidValueError.
						self should: [ io rebindOutput: 'Y' to: other ] raise: ORTInvalidValueError ] ]
]

{ #category : 'tests' }
ORTBindingTest >> testBindingRejectsAbsentRequiredInput [

	ORTSession onBytes: ORTFeatureScores model do: [ :session |
			session binding closeAfter: [ :io |
				self should: [ io bindInput: 'A' to: (ORTAbsentValue of: session inputs first valueType) ] raise: ORTInvalidValueError ] ]
]

{ #category : 'tests' }
ORTBindingTest >> testCancelledRunKeepsBufferWritable [

	self whileQueueBusy: [
			ORTSession onBytes: ORTTestModels direct do: [ :session |
					ORTTensor from: #( #( 2 3 ) ) type: #float do: [ :x |
							| run |
							run := session runAsync: { ('X' -> x) }.
							run cancel.
							self should: [ run wait ] raise: ORTRunCancelledError.
							x refill: #( 4 5 ).
							self assert: x values equals: #( 4 5 ) ] ] ]
]

{ #category : 'tests - background' }
ORTBindingTest >> testClosedSession [

	ORTSession onBytes: ORTTestModels squares do: [ :session |
			session binding closeAfter: [ :io |
					session close.
					self should: [ io evaluate ] raise: ORTClosedError.
					self should: [ io bindOutput: 'Y' ] raise: ORTClosedError ] ]
]

{ #category : 'tests - outputs' }
ORTBindingTest >> testDirectOutput [

	self checkDirectOutput: ORTTestModels direct mixed: false
]

{ #category : 'tests' }
ORTBindingTest >> testDirectShapeMismatch [

	ORTSession onBytes: ORTTestModels direct do: [ :session |
			ORTTensor from: #( #( 2 3 ) ) type: #float do: [ :x |
					ORTTensor from: #( #( 0 0 ) #( 0 0 ) ) type: #float do: [ :y |
							session binding closeAfter: [ :io |
									io
										bindInput: 'X' to: x;
										bindOutput: 'X' to: y.
									self should: [ io evaluateAsync wait ] raise: ORTInvalidValueError.
									self should: [ y values ] raise: ORTInvalidValueError ] ] ] ]
]

{ #category : 'tests' }
ORTBindingTest >> testDynamicOutput [

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			session binding closeAfter: [ :io |
					io bindOutput: 'sum'.
					#( #( #( 1 2 ) ) #( #( 1 2 ) #( 3 4 ) ) ) do: [ :data |
							ORTTensor from: data type: #float do: [ :x |
									io
										clearInputs;
										bindInput: 'a' to: x;
										bindInput: 'b' to: x.
									self assert: (io evaluate at: 'sum') equals: (data collect: [ :row | row collect: [ :each | each * 2 ] ]) ] ] ] ]
]

{ #category : 'tests' }
ORTBindingTest >> testFailedReservation [

	#( true false ) do: [ :sumFirst |
			self checkReservation: sumFirst background: false.
			self checkReservation: sumFirst background: true ]
]

{ #category : 'tests' }
ORTBindingTest >> testFailedRunKeepsBufferWritable [

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			ORTTensor from: #( #( 2 3 ) ) type: #float do: [ :x |
					ORTTensor from: #( 1 2 3 ) type: #float do: [ :wrong |
							| inputs |
							inputs := {
								          ('a' -> x).
								          ('b' -> wrong) }.
							self should: [ session run: inputs ] raise: ORTStatusError.
							x refill: #( 4 5 ).
							self should: [ (session runAsync: inputs) wait ] raise: ORTStatusError.
							x refill: #( 6 7 ).
							self assert: x values equals: #( 6 7 ) ] ] ]
]

{ #category : 'tests' }
ORTBindingTest >> testFailedWrite [

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			ORTTensor from: #( #( 1 2 ) ) type: #float do: [ :x |
					ORTTensor from: #( #( 0 0 ) ) type: #float do: [ :y |
							session binding closeAfter: [ :io |
									io
										bindInput: 'a' to: x;
										bindInput: 'b' to: x;
										bindOutput: 'sum' to: y;
										bindOutput: 'product'.
									self assert: (io evaluate at: 'sum') equals: #( #( 2 4 ) ).
									ORTTensor from: #( #( 1 2 ) #( 3 4 ) ) type: #float do: [ :large |
											io rebindInput: 'a' to: large.
											self should: [ io evaluate ] raise: ORTStatusError.
											self should: [ y values ] raise: ORTInvalidValueError ].
									x refill: #( 3 4 ).
									io rebindInput: 'a' to: x.
									self assert: (io evaluate at: 'product') equals: #( #( 9 16 ) ).
									self assert: y values equals: #( 6 8 ) ] ] ] ]
]

{ #category : 'tests - outputs' }
ORTBindingTest >> testMixedDirectOutput [

	self checkDirectOutput: ORTTestModels mixed mixed: true
]

{ #category : 'tests' }
ORTBindingTest >> testOriginalSessionClosed [

	self withModelFile: [ :file |
			ORTSession onFile: file do: [ :session |
					session binding closeAfter: [ :old |
							session close.
							self assert: old isClosed.
							session reopen.
							self assert: old isClosed.
							self should: [ old evaluate ] raise: ORTClosedError.
							session binding closeAfter: [ :new | self deny: new isClosed ] ] ] ]
]

{ #category : 'tests - background' }
ORTBindingTest >> testQueueRefusal [

	| queue previous |
	queue := self needLibrary runQueue.
	previous := queue capacity.
	self withSquares: [ :io :x :y |
			[
				queue capacity: 0.
				self should: [ io evaluateAsync ] raise: ORTRunRefusedError ] ensure: [ queue capacity: previous ].
			self should: [ y values ] raise: ORTInvalidValueError.
			self assert: (io evaluateAsync wait at: 'Y') equals: #( #( 1 4 ) #( 9 16 ) #( 25 36 ) ) ]
]

{ #category : 'tests - background' }
ORTBindingTest >> testQueuedCancellation [

	self whileQueueBusy: [
			self withSquares: [ :io :x :y |
					| run |
					io evaluate.
					x refill: #( 2 4 6 8 10 12 ).
					run := io evaluateAsync.
					[
						self assert: run state equals: #queued.
						self checkBusy: io input: x output: y ] ensure: [ run cancel ].
					self should: [ run wait ] raise: ORTRunCancelledError.
					self deny: run hasStarted.
					self should: [ y values ] raise: ORTInvalidValueError.
					self assert: (io evaluate at: 'Y') equals: #( #( 2 8 ) #( 18 32 ) #( 50 72 ) ) ] ]
]

{ #category : 'tests - background' }
ORTBindingTest >> testQueuedCloseAndTermination [

	| run |
	self whileQueueBusy: [
			self withSquares: [ :io :x :y |
					| ready process |
					ready := Semaphore new.
					process := [
						           run := io evaluateAsync.
						           ready signal.
						           run wait ] fork.
					ready wait.
					process terminate.
					self assert: run state equals: #queued ].
			Smalltalk garbageCollect ].
	self assert: (run wait at: 'Y') equals: #( #( 1 4 ) #( 9 16 ) #( 25 36 ) )
]

{ #category : 'tests' }
ORTBindingTest >> testRebind [

	self withSquares: [ :io :x :y |
			self should: [ io bindInput: 'X' to: x ] raise: ORTInvalidValueError.
			self should: [ io bindOutput: 'Y' ] raise: ORTInvalidValueError.
			self should: [ io rebindOutput: 'Y' to: x ] raise: ORTInvalidValueError.
			self should: [ io rebindInput: 'X' to: y ] raise: ORTInvalidValueError.
			io clearOutputs.
			self should: [ io evaluate ] raise: ORTInvalidValueError.
			io bindOutput: 'Y'.
			self assert: (io evaluate at: 'Y') equals: #( #( 1 4 ) #( 9 16 ) #( 25 36 ) ).
			ORTTensor from: #( #( 2 4 ) #( 6 8 ) #( 10 12 ) ) type: #float do: [ :second |
					io rebindInput: 'X' to: second.
					self assert: (io evaluate at: 'Y') equals: #( #( 2 8 ) #( 18 32 ) #( 50 72 ) ) ].
			io clearInputs.
			self should: [ io evaluate ] raise: ORTInvalidValueError ]
]

{ #category : 'tests' }
ORTBindingTest >> testRefill [

	self withSquares: [ :io :x :y |
			| first a b |
			a := self addressOf: x.
			b := self addressOf: y.
			first := io evaluate.
			x refill: #( 2 4 6 8 10 12 ).
			self assert: (io evaluate at: 'Y') equals: #( #( 2 8 ) #( 18 32 ) #( 50 72 ) ).
			self assert: y values equals: #( 2 8 18 32 50 72 ).
			self assert: (first at: 'Y') equals: #( #( 1 4 ) #( 9 16 ) #( 25 36 ) ).
			self assert: (self addressOf: x) equals: a.
			self assert: (self addressOf: y) equals: b.
			self should: [ x refill: #( 0 ) ] raise: ORTInvalidTensorError.
			self assert: x values equals: #( 2 4 6 8 10 12 ) ]
]

{ #category : 'tests' }
ORTBindingTest >> testRefusedRunKeepsBufferWritable [

	| queue previous |
	queue := self needLibrary runQueue.
	previous := queue capacity.
	ORTSession onBytes: ORTTestModels squares do: [ :session |
			ORTTensor
				fromArray: (1 to: 6)
				shape: #( 3 2 )
				type: #float
				do: [ :x |
						[
							queue capacity: 0.
							self should: [ session runAsync: { ('X' -> x) } ] raise: ORTRunRefusedError ] ensure: [ queue capacity: previous ].
						x refill: #( 6 5 4 3 2 1 ).
						self assert: x values equals: #( 6 5 4 3 2 1 ) ] ]
]

{ #category : 'tests' }
ORTBindingTest >> testRequiredSparseCannotBeAbsent [

	ORTSession onBytes: ORTFeatureScores model do: [ :session |
			| absent |
			absent := ORTAbsentValue of: session inputs first valueType.
			ORTTensor from: #( #( 1 ) #( 2 ) ) type: #float do: [ :weights |
					| inputs ledger |
					inputs := {
						          ('A' -> absent).
						          ('B' -> weights) }.
					ledger := ORTLedgerTable
						          watch: [
								          self should: [ session run: inputs ] raise: ORTInvalidValueError.
								          self should: [ session runAsync: inputs ] raise: ORTInvalidValueError ]
						          failingAt: 1.
					self deny: ledger callFailed ] ]
]

{ #category : 'tests - outputs' }
ORTBindingTest >> testResultKeysBelongToCaller [

	self withSquares: [ :io :x :y |
			self changeKeyOf: io evaluate.
			self assert: (io evaluateAsync wait at: 'Y') equals: #( #( 1 4 ) #( 9 16 ) #( 25 36 ) ) ]
]

{ #category : 'tests' }
ORTBindingTest >> testReuse [

	| count measurements |
	count := (OSEnvironment current at: 'ONNXRUNTIME_STRESS' ifAbsent: [ '0' ]) = '1'
		         ifTrue: [ 10000 ]
		         ifFalse: [ 100 ].
	self timeLimit: 5 minutes.
	measurements := self measure: count.
	self assert: measurements first last third value equals: count * 2.
	self assert: measurements last last third value equals: 2.
	self assert: measurements last last fifth value equals: count.
	self assert: measurements last last last value equals: 1.
	OSEnvironment current
		at: 'ONNXRUNTIME_BENCHMARK'
		ifPresent: [ :path | path asFileReference writeStreamDo: [ :stream | stream print: measurements ] ]
]

{ #category : 'tests' }
ORTBindingTest >> testRunRejectedBeforeSharing [

	self withClosedSecond: [ :first :second |
			ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
					| feed |
					feed := OrderedDictionary new
						        at: 'a' put: first;
						        at: 'b' put: second;
						        yourself.
					self should: [ session run: feed ] raise: ORTClosedError.
					first refill: #( 3 4 ).
					self should: [ session runAsync: feed ] raise: ORTClosedError ] ]
]

{ #category : 'tests - background' }
ORTBindingTest >> testRunningCancelAndRetry [

	self withLoop: [ :io :x :y :steps |
			| run |
			run := io evaluateAsync.
			[ self waitUntilRunning: run ] ensure: [ run cancel ].
			self should: [ run wait ] raise: ORTRunCancelledError.
			self should: [ y bytes ] raise: ORTInvalidValueError.
			steps refill: #( 1 ).
			self assert: (io evaluateAsync wait at: 'y') equals: y asPharoValue.
			self deny: y values equals: #( 0 0 0 0 ) ]
]

{ #category : 'tests - background' }
ORTBindingTest >> testRunningClose [

	| run |
	[
		self withLoop: [ :io :x :y :steps |
				run := io evaluateAsync.
				self waitUntilRunning: run.
				self checkBusy: io input: x output: y ].
		Smalltalk garbageCollect ] ensure: [ run ifNotNil: [ run cancel ] ].
	self should: [ run wait ] raise: ORTRunCancelledError.
	self assert: run hasStarted
]

{ #category : 'tests' }
ORTBindingTest >> testSequenceRejectedBeforeSharing [

	self withClosedSecond: [ :first :second |
			self
				should: [
						ORTSequence withAll: {
								first.
								second } ]
				raise: ORTClosedError ]
]

{ #category : 'tests - background' }
ORTBindingTest >> testSharedTensor [

	self withSquares: [ :io :x :y |
			ORTSequence withAll: { y } do: [ :sequence |
					self should: [ io evaluate ] raise: ORTInvalidValueError.
					self should: [ y refill: #( 1 2 3 4 5 6 ) ] raise: ORTInvalidValueError ] ]
]

{ #category : 'tests' }
ORTBindingTest >> testSparse [

	ORTSession onFile: self referenceDirectory / 'constant.onnx' do: [ :s |
			s binding closeAfter: [ :io |
					io bindOutput: 'values'.
					self assert: (io evaluate at: 'values') indices equals: #( 2 3 5 ) ] ].
	ORTSession onBytes: ORTFeatureScores model do: [ :s |
			(ORTSparseData
				 coo: #( 2 2 )
				 type: #float
				 values: #( 2 )
				 pairs: #( 1 0 )) asNative closeAfter: [ :a |
					ORTTensor from: #( #( 2 ) #( 3 ) ) type: #float do: [ :b |
							s binding closeAfter: [ :io |
									io
										bindInput: 'A' to: a;
										bindInput: 'B' to: b;
										bindOutput: 'Y'.
									self assert: (io evaluate at: 'Y') equals: #( #( 0 ) #( 4 ) ) ] ] ] ]
]

{ #category : 'tests' }
ORTBindingTest >> testSuccessfulRunSharesInput [

	ORTSession onBytes: ORTTestModels direct do: [ :session |
			{
				[ :inputs | session run: inputs ].
				[ :inputs | (session runAsync: inputs) wait ] } do: [ :run |
					ORTTensor from: #( #( 2 3 ) ) type: #float do: [ :x |
							((run value: { ('X' -> x) }) at: 'X') closeAfter: [ :result |
									self should: [ x refill: #( 4 5 ) ] raise: ORTInvalidValueError.
									self assert: result values equals: #( 2 3 ) ] ] ] ]
]

{ #category : 'tests' }
ORTBindingTest >> testUpstreamTypes [

	| rows |
	rows := STONJSON fromString: (self referenceDirectory / 'bindings.json') contents.
	self assert: rows size equals: 15.
	rows do: [ :row | self checkIdentity: row ]
]

{ #category : 'tests - background' }
ORTBindingTest >> testWaiterCanBindCancelledInput [

	self whileQueueBusy: [
			ORTSession onBytes: ORTTestModels direct do: [ :session |
					ORTTensor from: #( #( 2 3 ) ) type: #float do: [ :x |
							ORTTensor from: #( #( 4 5 ) ) type: #float do: [ :y |
									session binding closeAfter: [ :io |
											| run |
											io bindInput: 'X' to: y.
											run := session runAsync: { ('X' -> x) }.
											self cancel: run withWaiter: [
													run awaitEnd.
													io
														bindOutput: 'X' to: x;
														evaluate.
													x values ] ] ] ] ] ]
]

{ #category : 'tests - background' }
ORTBindingTest >> testWaiterCanRefillCancelledInput [

	self whileQueueBusy: [
			ORTSession onBytes: ORTTestModels direct do: [ :session |
					ORTTensor from: #( #( 2 3 ) ) type: #float do: [ :x |
							| run |
							run := session runAsync: { ('X' -> x) }.
							self cancel: run withWaiter: [
									[ run wait ]
										on: ORTRunCancelledError
										do: [ :cancelled |
												x refill: #( 4 5 ).
												x values ] ] ] ] ]
]

{ #category : 'private' }
ORTBindingTest >> waitUntilRunning: run [

	[ run state = #queued ] whileTrue: [ 1 milliSecond wait ].
	self assert: run state equals: #running
]

{ #category : 'private' }
ORTBindingTest >> whileQueueBusy: aBlock [

	self withLoop: [ :io :x :y :steps |
			| run |
			run := io evaluateAsync.
			[
				self waitUntilRunning: run.
				aBlock value ] ensure: [
					run cancel.
					run awaitEnd ] ]
]

{ #category : 'private' }
ORTBindingTest >> withClosedSecond: aBlock [

	ORTTensor from: #( #( 1 2 ) ) type: #float do: [ :first |
			ORTTensor from: #( #( 2 3 ) ) type: #float do: [ :second |
					second close.
					aBlock value: first value: second.
					first refill: #( 4 5 ).
					self assert: first values equals: #( 4 5 ) ] ]
]

{ #category : 'private' }
ORTBindingTest >> withLoop: aBlock [

	ORTSession onBytes: ORTTestModels repeatedProduct do: [ :session |
			ORTTensor from: 1000000000000 type: #int64 do: [ :steps |
					ORTTensor from: #( #( 0.1 0.2 ) #( 0.3 0.4 ) ) type: #float do: [ :x |
							ORTTensor from: #( #( 0 0 ) #( 0 0 ) ) type: #float do: [ :y |
									session binding closeAfter: [ :io |
											io
												bindInput: 'x' to: x;
												bindInput: 'steps' to: steps;
												bindOutput: 'y' to: y.
											aBlock
												value: io
												value: x
												value: y
												value: steps ] ] ] ] ]
]

{ #category : 'private' }
ORTBindingTest >> withSquares: aBlock [

	ORTSession onBytes: ORTTestModels squares do: [ :session |
			ORTTensor
				fromArray: (1 to: 6)
				shape: #( 3 2 )
				type: #float
				do: [ :x |
						ORTTensor
							fromArray: #( 0 0 0 0 0 0 )
							shape: #( 3 2 )
							type: #float
							do: [ :y |
									session binding closeAfter: [ :io |
											io
												bindInput: 'X' to: x;
												bindOutput: 'Y' to: y.
											aBlock value: io value: x value: y ] ] ] ]
]

{ #category : 'private' }
ORTBindingTest >> withSumFirst: sumFirst do: aBlock [

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			ORTTensor from: #( #( 1 2 ) ) type: #float do: [ :x |
					ORTTensor from: #( #( 0 0 ) ) type: #float do: [ :sum |
							ORTTensor from: #( #( 0 0 ) ) type: #float do: [ :product |
									session binding closeAfter: [ :io |
											io
												bindInput: 'a' to: x;
												bindInput: 'b' to: x.
											sumFirst ifTrue: [ io bindOutput: 'sum' to: sum ].
											io bindOutput: 'product' to: product.
											sumFirst ifFalse: [ io bindOutput: 'sum' to: sum ].
											aBlock
												value: io
												value: x
												value: sum
												value: product ] ] ] ] ]
]
