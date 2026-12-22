"
I check who releases what, and that nothing native is used once it is gone. A mistake here does not fail: it crashes the VM, or takes more and more memory.
"
Class {
	#name : 'ORTOwnershipTest',
	#superclass : 'ORTTestCase',
	#category : 'ONNXRuntime-Tests-Sessions',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Sessions'
}

{ #category : 'private' }
ORTOwnershipTest >> callsDuring: aBlock [

	^ ORTCountingTable during: aBlock
]

{ #category : 'private' }
ORTOwnershipTest >> forget: aCount [
	"In a method of its own, so that nothing on the stack keeps the last ones."

	aCount timesRepeat: [
			ORTTensor from: 1 type: #float.
			ORTSession onBytes: ORTTestModels arithmetic ]
]

{ #category : 'private' }
ORTOwnershipTest >> rows [

	^ {
		  ('a' -> #( #( 1 2 ) )).
		  ('b' -> #( #( 1 2 ) )) }
]

{ #category : 'private' }
ORTOwnershipTest >> runTogether: blocks collecting: unexpected [
	"Evaluate each block in a process of its own, in any order, and wait for them all."

	| done |
	done := Semaphore new.
	blocks shuffled do: [ :block |
			[
				Processor yield.
				[ block value ]
					on: Error
					do: [ :error | error class = ORTClosedError ifFalse: [ unexpected add: error ] ].
				done signal ] forkAt: Processor userBackgroundPriority + (1 to: 3) atRandom ].
	blocks size timesRepeat: [ done wait ]
]

{ #category : 'running' }
ORTOwnershipTest >> setUp [

	super setUp.
	self needLibrary
]

{ #category : 'tests - closing' }
ORTOwnershipTest >> testClosedSession [

	| session |
	session := ORTSession onBytes: ORTTestModels arithmetic.
	self deny: session isClosed.
	session close.
	self assert: session isClosed.
	self should: [ session evaluate: self rows ] raise: ORTClosedError.
	self should: [ session metadata ] raise: ORTClosedError.
	self should: [ session close ] raise: ORTClosedError.
	self
		should: [ session reopen ]
		raise: ORTClosedError
		whoseDescriptionIncludes: 'bytes'
		description: 'It says why'
]

{ #category : 'tests - closing' }
ORTOwnershipTest >> testClosedTensor [

	| tensor |
	tensor := ORTTensor from: #( 1 2 ) type: #float.
	self deny: tensor isClosed.
	tensor close.
	self assert: tensor isClosed.
	self should: [ tensor values ] raise: ORTClosedError.
	self should: [ tensor bytes ] raise: ORTClosedError.
	self should: [ tensor close ] raise: ORTClosedError
]

{ #category : 'tests - closing' }
ORTOwnershipTest >> testClosingWithTheBlock [

	| tensor session |
	tensor := ORTTensor from: 1 type: #float do: [ :each | each ].
	self assert: tensor isClosed.
	self
		should: [
				ORTSession onBytes: ORTTestModels arithmetic do: [ :each |
						session := each.
						self error: 'halfway' ] ]
		raise: Error
		whoseDescriptionIncludes: 'halfway'
		description: 'The error of the block'.
	self assert: session isClosed.
	"The block may close it."
	ORTTensor from: 1 type: #float do: [ :each | each close ]
]

{ #category : 'tests - errors' }
ORTOwnershipTest >> testErrorHalfwayReleasesTheInputs [

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			| calls |
			calls := self callsDuring: [
					         self
						         should: [
								         session evaluate: {
										         ('a' -> #( #( 1 2 ) )).
										         ('b' -> #( 1 2 3 )) } ]
						         raise: ORTStatusError ].
			self assert: (calls occurrencesOf: 'CreateTensorAsOrtValue') equals: 2.
			self assert: (calls occurrencesOf: 'ReleaseValue') equals: 2.
			self assert: (calls occurrencesOf: 'ReleaseStatus') equals: 1 ]
]

{ #category : 'tests - errors' }
ORTOwnershipTest >> testErrorHalfwayReleasesTheOutputs [
	"The model answers four values. The second one is a sequence, which has the type of its elements to release too."

	(ORTUncheckedSession onBytes: ORTTestModels otherOutputs) closeAfter: [ :session |
			| calls |
			calls := self callsDuring: [ self should: [ session evaluate: { ('x' -> #( #( 1 2 ) )) } ] raise: ORTUnsupportedTypeError ].
			self assert: (calls occurrencesOf: 'Run') equals: 1.
			self assert: (calls occurrencesOf: 'ReleaseValue') equals: 1 + 4.
			self
				assert: (calls occurrencesOf: 'ReleaseTypeInfo')
				equals: (calls occurrencesOf: 'GetTypeInfo') + (calls occurrencesOf: 'GetSequenceElementType') ]
]

{ #category : 'tests - errors' }
ORTOwnershipTest >> testErrorWhenOpeningReleasesTheOptions [

	| calls |
	calls := self callsDuring: [ self should: [ ORTSession onBytes: #[ 1 2 3 ] ] raise: ORTStatusError ].
	self assert: (calls occurrencesOf: 'CreateSessionOptions') equals: 1.
	self assert: (calls occurrencesOf: 'ReleaseSessionOptions') equals: 1.
	self assert: (calls occurrencesOf: 'ReleaseStatus') equals: 1.
	self assert: (calls occurrencesOf: 'ReleaseSession') equals: 0
]

{ #category : 'tests - errors' }
ORTOwnershipTest >> testEverythingIsReleasedOnce [
	"Two inputs and two outputs."

	| calls |
	calls := self callsDuring: [
			         ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
					         session
						         metadata;
						         evaluate: self rows ] ].
	self assert: (calls occurrencesOf: 'ReleaseSession') equals: 1.
	self assert: (calls occurrencesOf: 'ReleaseSessionOptions') equals: 1.
	self assert: (calls occurrencesOf: 'ReleaseModelMetadata') equals: 1.
	self assert: (calls occurrencesOf: 'ReleaseValue') equals: 4
]

{ #category : 'tests - forgotten' }
ORTOwnershipTest >> testForgottenObjectsAreReleased [

	| calls |
	calls := self callsDuring: [
			         self forget: 20.
			         3 timesRepeat: [
					         Smalltalk garbageCollect.
					         50 milliSeconds wait ] ].
	self assert: (calls occurrencesOf: 'ReleaseValue') equals: 20.
	self assert: (calls occurrencesOf: 'ReleaseSession') equals: 20
]

{ #category : 'tests - restart' }
ORTOwnershipTest >> testHandleOfAnotherRun [
	"What a handle does after a restart. ORTRestartCheck does the same with a real one."

	| runtime handle |
	runtime := ORTRuntime new.
	runtime instVarNamed: #workingSession put: Object new.
	handle := ORTHandle new
		          runtime: runtime
		          address: (ExternalAddress fromAddress: 16)
		          releaser: 'ReleaseValue'
		          description: 'tensor';
		          yourself.
	self deny: handle isOpen.
	self
		should: [ handle address ]
		raise: ORTClosedError
		whoseDescriptionIncludes: 'started again'
		description: 'It says why'.
	self should: [ handle release ] raise: ORTClosedError.
	self should: [ runtime call: 'ReleaseValue' with: #( nil ) ] raise: ORTClosedError.
	"The garbage collector finds nothing to release."
	handle finalize
]

{ #category : 'tests - memory' }
ORTOwnershipTest >> testMemoryDoesNotGrow [
	"Each turn opens a session and makes three tensors of 1 MB. One tensor forgotten in each turn would add 1 GB."

	| memory values turn before |
	self timeLimit: 5 minutes.
	OSPlatform current isWindows ifTrue: [ ^ self skip: 'The memory of a process is not read on Windows' ].
	memory := ORTProcessMemory new.
	values := ByteArray new: 1024 * 1024.
	turn := [
		        ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
				        ORTTensor
					        fromBytes: values
					        shape: {
							        (values size // 8).
							        2 }
					        type: #float
					        do: [ :tensor |
							        (session run: {
									         ('a' -> tensor).
									         ('b' -> tensor) }) do: [ :each | each close ] ].
				        self
					        should: [
							        session evaluate: {
									        ('a' -> #( 1 )).
									        ('b' -> #( 1 )) } ]
					        raise: ORTStatusError ] ].
	200 timesRepeat: turn.
	Smalltalk garbageCollect.
	before := memory residentBytes.
	1000 timesRepeat: turn.
	Smalltalk garbageCollect.
	self assert: memory residentBytes - before < (50 * 1024 * 1024)
]

{ #category : 'tests - processes' }
ORTOwnershipTest >> testOtherProcessesCloseAndUse [
	"Several processes use the same objects while others close them. Each one gets an answer or an ORTClosedError, nothing else."

	| unexpected |
	unexpected := OrderedCollection new.
	50 timesRepeat: [
			| session tensor |
			session := ORTSession onBytes: ORTTestModels arithmetic.
			tensor := ORTTensor from: #( #( 1 2 ) ) type: #float.
			self
				runTogether: (self usesOf: session with: tensor) , {
						[ tensor close ].
						[ session close ].
						[ session close ] }
				collecting: unexpected.
			self assert: session isClosed.
			self assert: tensor isClosed ].
	self assertEmpty: unexpected
]

{ #category : 'tests - closing' }
ORTOwnershipTest >> testOutputsOutliveTheSession [

	| results |
	results := ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			           ORTTensor from: #( #( 1 2 ) ) type: #float do: [ :tensor |
					           session run: {
							           ('a' -> tensor).
							           ('b' -> tensor) } ] ].
	self assert: (results at: 'sum') values equals: #( 2.0 4.0 ).
	results do: [ :each | each close ]
]

{ #category : 'tests - closing' }
ORTOwnershipTest >> testReopenAFile [

	self withModelFile: [ :file |
			| session |
			session := ORTSession onFile: file.
			session close.
			session reopen.
			self deny: session isClosed.
			self assert: ((session evaluate: self rows) at: 'sum') equals: #( #( 2.0 4.0 ) ).
			"An open one is closed first."
			session reopen.
			self assert: ((session evaluate: self rows) at: 'sum') equals: #( #( 2.0 4.0 ) ).
			session close ]
]

{ #category : 'tests - closing' }
ORTOwnershipTest >> testRunWithAClosedTensor [

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			| open closed |
			open := ORTTensor from: #( #( 1 2 ) ) type: #float.
			closed := ORTTensor from: #( #( 1 2 ) ) type: #float.
			closed close.
			self
				should: [
						session run: {
								('a' -> open).
								('b' -> closed) } ]
				raise: ORTClosedError.
			open close ]
]

{ #category : 'private' }
ORTOwnershipTest >> usesOf: aSession with: aTensor [

	^ {
		  [
			  (aSession run: {
					   ('a' -> aTensor).
					   ('b' -> aTensor) }) do: [ :each | each close ] ].
		  [ aTensor values ].
		  [ aSession metadata ] }
]
