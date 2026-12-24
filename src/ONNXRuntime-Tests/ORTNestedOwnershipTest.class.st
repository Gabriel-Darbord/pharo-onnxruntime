"
I check that every native value inside another one is released once, by who took it, also when something fails halfway. The garbage collector is not allowed to help: see ORTLedgerTable.
"
Class {
	#name : 'ORTNestedOwnershipTest',
	#superclass : 'ORTTestCase',
	#category : 'ONNXRuntime-Tests-Values',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Values'
}

{ #category : 'private' }
ORTNestedOwnershipTest >> assertBalanced: aLedger [

	self assertEmpty: aLedger live.
	self assertEmpty: aLedger wrongReleases.
	self assert: aLedger releasesElsewhere equals: 0
]

{ #category : 'private' }
ORTNestedOwnershipTest >> assertEveryFailureIsCleaned: aBlock [
	"Make the first native call of the block fail, then the second one, and so on until the block ends well."

	| ledger number |
	ORTLedgerTable releaseForgottenObjects.
	number := 0.
	[
		number := number + 1.
		ledger := ORTLedgerTable
			          watch: [
					          aBlock
						          on: ORTStatusError
						          do: [ :error | self assert: (error messageText includesSubstring: 'made to fail') ] ]
			          failingAt: number.
		self assertBalanced: ledger.
		ledger callFailed ] whileTrue.
	self assert: number > 20
]

{ #category : 'private' }
ORTNestedOwnershipTest >> dictionaries [

	^ {
		  ('stringToInt64' -> { ('b' -> 1) } asDictionary).
		  ('stringToFloat' -> { ('b' -> 1) } asDictionary).
		  ('stringToDouble' -> { ('b' -> 1) } asDictionary).
		  ('int64ToString' -> { (0 -> 'a') } asDictionary).
		  ('int64ToFloat' -> { (0 -> 1) } asDictionary).
		  ('int64ToDouble' -> { (0 -> 1) } asDictionary) }
]

{ #category : 'private' }
ORTNestedOwnershipTest >> evaluate: aModel with: aDictionary [

	^ ORTSession onBytes: aModel do: [ :session | session evaluate: aDictionary ]
]

{ #category : 'private' }
ORTNestedOwnershipTest >> forget: aCount [
	"In a method of its own, so that nothing on the stack keeps the last ones."

	aCount timesRepeat: [
			| sequence |
			sequence := ORTSequence from: #( 1 ) type: #float.
			sequence at: 1.
			ORTMap from: { (1 -> 1) } asDictionary keyType: #int64 valueType: #float ]
]

{ #category : 'private' }
ORTNestedOwnershipTest >> forgetBinding [

	| io |
	io := (ORTSession onBytes: ORTTestModels squares) binding.
	io
		bindInput: 'X' to: (ORTTensor fromArray: (1 to: 6) shape: #( 3 2 ) type: #float);
		bindOutput: 'Y';
		evaluate
]

{ #category : 'running' }
ORTNestedOwnershipTest >> setUp [

	super setUp.
	self needLibrary
]

{ #category : 'tests - ownership' }
ORTNestedOwnershipTest >> testChildOutlivesItsParent [

	| sequence first |
	sequence := ORTSequence from: #( #( 1 2 ) #( 3 ) ) type: #float.
	first := sequence at: 1.
	sequence close.
	self assert: first values equals: #( 1.0 2.0 ).
	first close
]

{ #category : 'tests - ownership' }
ORTNestedOwnershipTest >> testClosedValues [
	"Each use of a closed value is an error, and so is closing it again."

	| sequence map tensor |
	sequence := ORTSequence from: #( #( 1 2 ) ) type: #float.
	map := ORTMap from: { ('a' -> 1) } asDictionary keyType: #string valueType: #float.
	sequence close.
	map close.
	self assert: sequence isClosed.
	self assert: sequence printString equals: 'an ORTSequence(seq(tensor(float)) 1 closed)'.
	{
		[ sequence at: 1 ].
		[ sequence do: [ :each | each ] ].
		[ sequence asPharoValue ].
		[ sequence close ].
		[ map keys ].
		[ map values ].
		[ map asPharoValue ].
		[ map close ].
		[ ORTSequence withAll: { map } ].
		[ ORTSession onBytes: ORTTestModels sequences do: [ :session | session run: { ('tensors' -> sequence) } ] ] } do: [ :use |
		self should: use raise: ORTClosedError ].
	tensor := ORTTensor from: 1 type: #float.
	tensor close.
	self should: [ ORTSequence withAll: { tensor } ] raise: ORTClosedError
]

{ #category : 'tests - ownership' }
ORTNestedOwnershipTest >> testClosingInAnyOrder [
	"A tensor, a sequence that shares its memory, the session, the sequence that the session answered and a tensor taken from it. What is still open can be used."

	ORTLedgerTable releaseForgottenObjects.
	(1 to: 5) asArray permutationsDo: [ :order |
			| ledger |
			ledger := ORTLedgerTable forCurrentRuntime watch: [
					          | tensor sequence session results child all |
					          tensor := ORTTensor from: #( 1 2 ) type: #float.
					          sequence := ORTSequence withAll: {
							                      tensor.
							                      tensor }.
					          session := ORTSession onBytes: ORTTestModels sequences.
					          results := session run: { ('tensors' -> sequence) } outputs: #( 'same' ).
					          child := (results at: 'same') at: 2.
					          all := {
						                 tensor.
						                 child.
						                 sequence.
						                 (results at: 'same').
						                 session }.
					          order withIndexDo: [ :position :done |
							          (all at: position) close.
							          (order allButFirst: done) do: [ :each | self use: (all at: each) ] ] ].
			self assertBalanced: ledger ]
]

{ #category : 'tests - failures' }
ORTNestedOwnershipTest >> testFailureOfEachCallWithMaps [

	self assertEveryFailureIsCleaned: [ self evaluate: ORTTestModels dictionaries with: self dictionaries ].
	self assertEveryFailureIsCleaned: [
		self evaluate: ORTTestModels scoresByClass with: { ('scores' -> #( #( 0.25 0.75 ) #( 1 0 ) )) } ]
]

{ #category : 'tests - failures' }
ORTNestedOwnershipTest >> testFailureOfEachCallWithNativeValues [
	"The same when the caller closes the values."

	self assertEveryFailureIsCleaned: [
			ORTSequence from: #( #( 1 2 ) #( 3 ) ) type: #float do: [ :sequence |
					ORTSession onBytes: ORTTestModels sequences do: [ :session |
							| results |
							results := session run: { ('tensors' -> sequence) }.
							[ (results at: 'same') do: [ :each | each values ] ] ensure: [ results do: [ :each | each close ] ] ] ] ].
	self assertEveryFailureIsCleaned: [ ORTSequence emptyOf: #float do: [ :empty | empty asPharoValue ] ]
]

{ #category : 'tests - failures' }
ORTNestedOwnershipTest >> testFailureOfEachCallWithOptionalValues [

	self assertEveryFailureIsCleaned: [
			self evaluate: ORTTestModels optionals with: {
					('pair' -> nil).
					('several' -> #( #( 1 ) #( 2 3 ) )) } ]
]

{ #category : 'tests - failures' }
ORTNestedOwnershipTest >> testFailureOfEachCallWithSequences [
	"One run that answers a tensor, a sequence, maps and an optional value."

	self assertEveryFailureIsCleaned: [ self evaluate: ORTTestModels otherOutputs with: { ('x' -> #( #( 1 2 ) )) } ].
	self assertEveryFailureIsCleaned: [
		self evaluate: ORTTestModels sequenceOfStrings with: { ('texts' -> #( #( 'a' 'b' ) #( 'c' ) )) } ]
]

{ #category : 'tests - ownership' }
ORTNestedOwnershipTest >> testForgottenBinding [

	| ledger |
	ledger := ORTLedgerTable watch: [
			          self forgetBinding.
			          ORTCountingTable releaseForgottenObjects ].
	self assertEmpty: ledger live.
	self assertEmpty: ledger wrongReleases
]

{ #category : 'tests - ownership' }
ORTNestedOwnershipTest >> testForgottenValuesAreReleased [
	"Here the garbage collector does the work, and the ledger sees that it does."

	| ledger |
	ledger := ORTLedgerTable watch: [
			          self forget: 20.
			          3 timesRepeat: [
					          Smalltalk garbageCollect.
					          50 milliSeconds wait ] ].
	self assertEmpty: ledger live.
	self assertEmpty: ledger wrongReleases.
	self assert: ledger releasesElsewhere equals: 20 * 3
]

{ #category : 'tests - ownership' }
ORTNestedOwnershipTest >> testMemoryDoesNotGrow [
	"Each turn gives sequences of tensors of 1 MB to a model, and takes one from the answer. One forgotten in each turn would add 300 MB."

	| memory bytes turn before |
	self timeLimit: 5 minutes.
	OSPlatform current isWindows ifTrue: [ ^ self skip: 'The memory of a process is not read on Windows' ].
	memory := ORTProcessMemory new.
	bytes := ByteArray new: 1024 * 1024.
	turn := [
		        ORTSession onBytes: ORTTestModels sequences do: [ :session |
				        ORTTensor
					        fromBytes: bytes
					        shape: { (bytes size // 4) }
					        type: #float
					        do: [ :tensor |
							        ORTSequence
								        withAll: {
										        tensor.
										        tensor }
								        do: [ :sequence |
										        | results |
										        results := session run: { ('tensors' -> sequence) }.
										        ((results at: 'same') at: 1) close.
										        results do: [ :each | each close ] ] ] ].
		        self evaluate: ORTTestModels dictionaries with: self dictionaries.
		        self
			        should: [ self evaluate: ORTTestModels sequences with: { ('tensors' -> #( #( 1 ) #( #a ) )) } ]
			        raise: ORTInvalidTensorError ].
	100 timesRepeat: turn.
	Smalltalk garbageCollect.
	before := memory residentBytes.
	300 timesRepeat: turn.
	Smalltalk garbageCollect.
	self assert: memory residentBytes - before < (50 * 1024 * 1024)
]

{ #category : 'tests - ownership' }
ORTNestedOwnershipTest >> testOtherProcessesCloseAndUse [
	"One process reads a sequence while another one closes it. The reader gets the values or an ORTClosedError, nothing else."

	50 timesRepeat: [
			| sequence done answers |
			sequence := ORTSequence from: #( #( 1 2 ) #( 3 ) ) type: #float.
			done := Semaphore new.
			answers := OrderedCollection new.
			[
				[ answers add: sequence asPharoValue ]
					on: Error
					do: [ :error | answers add: error class ].
				done signal ] forkAt: Processor userBackgroundPriority + (1 to: 2) atRandom.
			[
				sequence close.
				done signal ] forkAt: Processor userBackgroundPriority + (1 to: 2) atRandom.
			2 timesRepeat: [ done wait ].
			self assert: ({
					 #( #( 1.0 2.0 ) #( 3.0 ) ).
					 ORTClosedError } includes: answers first) ]
]

{ #category : 'tests - ownership' }
ORTNestedOwnershipTest >> testPharoValuesStay [

	| results |
	results := self evaluate: ORTTestModels otherOutputs with: { ('x' -> #( #( 1 2 ) )) }.
	ORTLedgerTable releaseForgottenObjects.
	self assert: (results at: 'sequence') equals: #( #( #( 1.0 2.0 ) ) #( #( 1.0 2.0 ) ) ).
	self assert: ((results at: 'maps') first at: 1) equals: 2.0
]

{ #category : 'tests - ownership' }
ORTNestedOwnershipTest >> testRepeatedRuns [
	"Every native value and type is released when the run ends, not later by the garbage collector."

	| ledger |
	ledger := ORTLedgerTable watch: [
			          ORTSession onBytes: ORTTestModels otherOutputs do: [ :session |
					          20 timesRepeat: [
							          session evaluate: { ('x' -> #( #( 1 2 ) )) }.
							          self should: [ session evaluate: { ('x' -> #( #( 1 #two ) )) } ] raise: ORTInvalidTensorError ] ].
			          self evaluate: ORTTestModels dictionaries with: self dictionaries ].
	self assertBalanced: ledger.
	"One dense output, one sequence of two tensors, one sequence of one map with its keys and values, and one optional tensor."
	self assert: (ledger calls occurrencesOf: 'GetValue') equals: 20 * (2 + 3).
	self assert: (ledger calls occurrencesOf: 'Run') equals: 20 + 1.
	self assert: (ledger calls occurrencesOf: 'ReleaseValue') equals: 20 * (1 + 4 + 5) + (6 * 3 + 6)
]

{ #category : 'tests - ownership' }
ORTNestedOwnershipTest >> testSequenceFromOneModelToTheNext [
	"Nothing is copied into the image."

	| ledger |
	ledger := ORTLedgerTable watch: [
			          ORTSession onBytes: ORTTestModels otherOutputs do: [ :first |
					          ORTSession onBytes: ORTTestModels sequences do: [ :next |
							          ORTTensor from: #( #( 1 2 ) ) type: #float do: [ :tensor |
									          | made |
									          made := (first run: { ('x' -> tensor) } outputs: #( 'sequence' )) at: 'sequence'.
									          made closeAfter: [ :sequence |
											          (next run: { ('tensors' -> sequence) } outputs: #( 'length' )) do: [ :each |
													          self assert: each asPharoValue equals: 2.
													          each close ] ] ] ] ] ].
	self assertBalanced: ledger.
	self assert: (ledger calls occurrencesOf: 'GetValue') equals: 0
]

{ #category : 'tests - ownership' }
ORTNestedOwnershipTest >> testSparseBindingFailures [

	self assertEveryFailureIsCleaned: [
			ORTSession onBytes: ORTFeatureScores model do: [ :s |
					(ORTSparseData
						 coo: #( 2 2 )
						 type: #float
						 values: #( 2 )
						 pairs: #( 1 0 )) asNative closeAfter: [ :a |
							a asPharoValue.
							ORTTensor from: #( #( 2 ) #( 3 ) ) type: #float do: [ :b |
									s binding closeAfter: [ :io |
											io
												bindInput: 'A' to: a;
												bindInput: 'B' to: b;
												bindOutput: 'Y'.
											io evaluateAsync wait ] ] ] ] ]
]

{ #category : 'tests - ownership' }
ORTNestedOwnershipTest >> testStringsThatAreNotInUTF8 [
	"The conversion fails after the native calls went well, in a part of a value."

	#( 'names' 'several' 'byName' ) do: [ :name |
			self assertBalanced: (ORTLedgerTable watch: [
						 self
							 should: [
									 ORTSession
										 onBytes: ORTTestModels brokenStrings
										 do: [ :session | session evaluate: { ('scores' -> #( #( 1 2 ) )) } outputs: { name } ] ]
							 raise: ORTInvalidStringError ]) ]
]

{ #category : 'private' }
ORTNestedOwnershipTest >> use: anObject [
	"A session has inputs, a value has a Pharo value."

	(anObject isKindOf: ORTSession)
		ifTrue: [ self assert: ((anObject evaluate: { ('tensors' -> #( 1 )) }) at: 'length') equals: 1 ]
		ifFalse: [ self assert: (#( #( 1.0 2.0 ) #( #( 1.0 2.0 ) #( 1.0 2.0 ) ) ) includes: anObject asPharoValue) ]
]
