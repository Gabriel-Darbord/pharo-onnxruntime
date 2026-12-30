"
I am a function table that writes down each native object that the library gives, and strikes it out when it is released. What is left was not released. I also count the releases made by another process than the one that I watch and the ones of the run queues: the one that finalizes forgotten objects is another one, so nobody can take its work for a good cleanup.

I can make one call fail, to check what is released when something goes wrong halfway.

Example:

	ledger := ORTLedgerTable watch: [ (ORTTensor from: 1 type: #float) close ].
	ledger live.               ""nothing""
	ledger releasesElsewhere.  ""0""

Instance variables:
- live: a dictionary from the address of each object that is not released to the function that gave it
- wrongReleases: the functions that released an object which was not there
- watchedProcess: the process of the block that I watch
- releasesElsewhere: how many releases another process made
- failingCall: which call to make fail, or nil. The first one is 1, and the releases do not count
- callsThatFail: how many calls that can fail were made
"
Class {
	#name : 'ORTLedgerTable',
	#superclass : 'ORTCountingTable',
	#instVars : [
		'live',
		'wrongReleases',
		'watchedProcess',
		'releasesElsewhere',
		'failingCall',
		'callsThatFail'
	],
	#category : 'ONNXRuntime-Tests-Support',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Support'
}

{ #category : 'accessing' }
ORTLedgerTable class >> releasers [
	"The function that releases what each function gives. The others give a number, a string, or an address inside another object. The last argument says where the address is written."

	^ Dictionary newFromPairs:
		  #( 'CreateIoBinding' 'ReleaseIoBinding' 'CreateSparseTensorAsOrtValue' 'ReleaseValue' 'GetSparseTensorValuesTypeAndShape'
		     'ReleaseTensorTypeAndShapeInfo' 'GetSparseTensorIndicesTypeShape' 'ReleaseTensorTypeAndShapeInfo'
		     'CreateTensorAsOrtValue' 'ReleaseValue' 'CreateValue' 'ReleaseValue' 'GetValue' 'ReleaseValue' 'Run' 'ReleaseValue'
		     'CreateRunOptions' 'ReleaseRunOptions' 'GetTypeInfo' 'ReleaseTypeInfo' 'GetMapValueType' 'ReleaseTypeInfo'
		     'GetSequenceElementType' 'ReleaseTypeInfo' 'GetOptionalContainedTypeInfo' 'ReleaseTypeInfo' 'SessionGetInputTypeInfo'
		     'ReleaseTypeInfo' 'SessionGetOutputTypeInfo' 'ReleaseTypeInfo' 'SessionGetOverridableInitializerTypeInfo'
		     'ReleaseTypeInfo' 'GetTensorTypeAndShape' 'ReleaseTensorTypeAndShapeInfo' 'CreateSessionOptions' 'ReleaseSessionOptions'
		     'CreateSession' 'ReleaseSession' 'CreateSessionFromArray' 'ReleaseSession' )
]

{ #category : 'counting' }
ORTLedgerTable class >> watch: aBlock failingAt: anInteger [
	"The same, where one call fails before it does anything. The block has to handle its error. It does not release the objects forgotten before."

	^ self forCurrentRuntime
		  failingCall: anInteger;
		  watch: aBlock
]

{ #category : 'calling' }
ORTLedgerTable >> call: aName with: arguments [

	| result |
	(aName beginsWith: 'Release') ifTrue: [
			self noteReleaseOf: arguments first asInteger by: aName.
			^ super call: aName with: arguments ].
	self failIfAskedIn: aName.
	result := super call: aName with: arguments.
	self noteResultsOf: aName in: arguments.
	^ result
]

{ #category : 'accessing' }
ORTLedgerTable >> callFailed [
	"Whether the call that should fail was reached."

	^ failingCall isNotNil and: [ callsThatFail >= failingCall ]
]

{ #category : 'private' }
ORTLedgerTable >> failIfAskedIn: aName [
	"The functions that read a status answer no status themselves."

	aName = 'AllocatorFree' ifTrue: [ ^ self ].
	(aName beginsWith: 'GetError') ifTrue: [ ^ self ].
	callsThatFail := callsThatFail + 1.
	callsThatFail = failingCall ifFalse: [ ^ self ].
	ORTStatusError new
		function: aName code: 1 message: 'This call was made to fail';
		signal
]

{ #category : 'initialization' }
ORTLedgerTable >> failingCall: anInteger [

	failingCall := anInteger
]

{ #category : 'calling' }
ORTLedgerTable >> finish: aPendingCall [

	| arguments result |
	arguments := aPendingCall arguments.
	result := super finish: aPendingCall.
	self noteResultsOf: aPendingCall name in: arguments.
	^ result
]

{ #category : 'initialization' }
ORTLedgerTable >> initialize [

	super initialize.
	live := Dictionary new.
	wrongReleases := OrderedCollection new.
	releasesElsewhere := 0.
	callsThatFail := 0
]

{ #category : 'accessing' }
ORTLedgerTable >> live [
	"The functions that gave what is not released yet."

	^ live values
]

{ #category : 'private' }
ORTLedgerTable >> noteObjectAt: anInteger from: aName [
	"The library uses an address again once it is released."

	(live includesKey: anInteger) ifTrue: [ wrongReleases add: 'behind my back: ' , (live at: anInteger) ].
	live at: anInteger put: aName
]

{ #category : 'private' }
ORTLedgerTable >> noteReleaseOf: anInteger by: aName [
	"The processes of the queues have names that begin like this."

	| process |
	aName = 'ReleaseStatus' ifTrue: [ ^ self ].
	process := Processor activeProcess.
	(process == watchedProcess or: [ process name beginsWith: 'ONNX Runtime ' ]) ifFalse: [
		releasesElsewhere := releasesElsewhere + 1 ].
	live removeKey: anInteger ifAbsent: [ wrongReleases add: aName ]
]

{ #category : 'private' }
ORTLedgerTable >> noteResultsOf: aName in: arguments [
	"The function wrote the addresses where its last argument points: a run as many as it has outputs, and the others one."

	| count |
	aName = 'GetBoundOutputValues' ifTrue: [
			| array |
			array := (arguments at: 3) pointerAt: 1.
			1 to: (arguments last uint64AtOffset: 0) do: [ :i |
			self noteObjectAt: (array pointerAt: i - 1 * ExternalAddress wordSize + 1) asInteger from: aName ].
			^ self ].
	(self class releasers includesKey: aName) ifFalse: [ ^ self ].
	count := aName = 'Run'
		         ifTrue: [ arguments at: arguments size - 1 ]
		         ifFalse: [ 1 ].
	1 to: count do: [ :index |
	self noteObjectAt: (arguments last pointerAt: index - 1 * ExternalAddress wordSize + 1) asInteger from: aName ]
]

{ #category : 'calling' }
ORTLedgerTable >> pendingCall: aName with: arguments in: aWorker [

	self failIfAskedIn: aName.
	^ super pendingCall: aName with: arguments in: aWorker
]

{ #category : 'accessing' }
ORTLedgerTable >> releasesElsewhere [

	^ releasesElsewhere
]

{ #category : 'counting' }
ORTLedgerTable >> watch: aBlock [

	watchedProcess := Processor activeProcess.
	super watch: aBlock
]

{ #category : 'accessing' }
ORTLedgerTable >> wrongReleases [

	^ wrongReleases
]
