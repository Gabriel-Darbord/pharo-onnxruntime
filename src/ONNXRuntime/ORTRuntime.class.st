"
I am ONNX Runtime loaded in this process: its function table, its environment and its default allocator. There is one current instance, made at the first use, and made again after the image was started again.

I make the native calls one at a time: a call and the checks before it run in #critical:, so that no other process closes a tensor or a session between the check and the call. What takes long, such as making Pharo arrays of a large tensor, happens outside of it, while the ORTHandle of the tensor is held. There are two exceptions, and each works in a thread of its own, for an ORTRunQueue: a run that was asked with #runAsync: or #evaluateAsync:, and the opening of a model. A run holds what it uses in another way: see ORTHandle. An opening uses nothing that another process can close.

The official builds of ONNX Runtime send usage events to Microsoft. I turn this off before I load the library.

Example:

	ORTRuntime current version. ""'1.32.0'""

Instance variables:
- library: the ORTLibrary I come from
- version: the version of the release, read when I was loaded
- table: the functions of the C API
- environment: the address of the OrtEnv
- allocator: the address of the default OrtAllocator
- mutex: held during the native calls that I make myself
- runQueue: the runs that go on while the image works
- openingQueue: the openings of models, which go on while the image works
- workingSession: the session of the image in which my addresses are valid
"
Class {
	#name : 'ORTRuntime',
	#superclass : 'Object',
	#instVars : [
		'library',
		'table',
		'environment',
		'allocator',
		'mutex',
		'workingSession',
		'version',
		'runQueue',
		'openingQueue'
	],
	#classInstVars : [
		'current',
		'currentMutex'
	],
	#category : 'ONNXRuntime-Native',
	#package : 'ONNXRuntime',
	#tag : 'Native'
}

{ #category : 'accessing' }
ORTRuntime class >> current [
	"The runtime of this process, with its library loaded at the first use."

	^ currentMutex critical: [
			  (current isNotNil and: [ current isValid ]) ifFalse: [ current := self on: ORTLibrary find ].
			  current ]
]

{ #category : 'class initialization' }
ORTRuntime class >> initialize [

	currentMutex := ORTMutex new
]

{ #category : 'instance creation' }
ORTRuntime class >> on: aLibrary [

	^ self new
		  startOn: aLibrary;
		  yourself
]

{ #category : 'class initialization' }
ORTRuntime class >> reset [
	"Look for the library again at the next use. What the runtime of before made stays valid."

	currentMutex critical: [ current := nil ]
]

{ #category : 'calling' }
ORTRuntime >> addressFrom: aBlock [
	"The address that a call writes where the argument of the block points."

	| out |
	out := ByteArray new: ExternalAddress wordSize.
	aBlock value: out.
	^ out pointerAt: 1
]

{ #category : 'accessing' }
ORTRuntime >> allocator [

	^ allocator
]

{ #category : 'strings' }
ORTRuntime >> cStringArrayFrom: aCollection [
	"An association from an array of pointers to C strings, which is nil when there are none, to the byte array that holds them all. That one stays where it is, and whoever uses the pointers keeps it alive."

	| content offsets pointers start |
	aCollection ifEmpty: [ ^ nil -> nil ].
	offsets := OrderedCollection new: aCollection size.
	content := ByteArray streamContents: [ :stream |
			           aCollection do: [ :each |
					           offsets add: stream position.
					           stream nextPutAll: (self cStringFrom: each) ] ].
	start := content tfPointerAddress asInteger.
	pointers := ByteArray new: offsets size * ExternalAddress wordSize.
	offsets withIndexDo: [ :offset :index | pointers uint64AtOffset: index - 1 * ExternalAddress wordSize put: start + offset ].
	^ pointers -> content
]

{ #category : 'strings' }
ORTRuntime >> cStringFrom: aString [

	| bytes |
	bytes := aString utf8Encoded.
	(bytes includes: 0) ifTrue: [ ORTInvalidTensorError signal: 'A string cannot hold a null character: ' , aString printString ].
	^ bytes copyWith: 0
]

{ #category : 'calling' }
ORTRuntime >> call: aName with: arguments [

	^ self critical: [
			  self isValid ifFalse: [
				  ORTClosedError signal: 'This runtime was loaded before the image was started again: use ORTRuntime current.' ].
			  table call: aName with: arguments ]
]

{ #category : 'calling' }
ORTRuntime >> complete: aBlock [
	"Evaluate the block to its end, also when somebody terminates this process meanwhile: Pharo lets an unwind block that began go to its end. So what the library gives always gets an owner, and nothing stays half changed. An error of the block is signaled after it.
	Whoever terminates this process waits for the block, so it must be short. It must not return from its method."

	| answer failure |
	[ ] ensure: [
			[ answer := aBlock value ]
				on: Error
				do: [ :error | failure := error ] ].
	failure ifNotNil: [ failure signal ].
	^ answer
]

{ #category : 'values' }
ORTRuntime >> countItemsOf: anAddress [
	"How many values a native sequence or map holds. A map holds two: its keys and its values."

	^ self sizeFrom: [ :out |
			  self call: 'GetValueCount' with: {
					  anAddress.
					  out } ]
]

{ #category : 'accessing' }
ORTRuntime >> cpuMemoryInfo [
	"Borrow the memory description of the default CPU allocator."

	^ self addressFrom: [ :out |
			  self call: 'AllocatorGetInfo' with: {
					  allocator.
					  out } ]
]

{ #category : 'calling' }
ORTRuntime >> critical: aBlock [
	"Evaluate the block while no other process makes a native call, closes a tensor or closes a session. It must be short, because the process of the user interface may wait for it: change native memory into Pharo objects outside of it."

	^ mutex critical: aBlock
]

{ #category : 'accessing' }
ORTRuntime >> environment [

	^ environment
]

{ #category : 'initialization' }
ORTRuntime >> initialize [

	super initialize.
	mutex := ORTMutex new.
	runQueue := ORTRunQueue on: self.
	openingQueue := (ORTRunQueue on: self)
		                beForOpenings;
		                yourself.
	workingSession := Smalltalk session
]

{ #category : 'calling' }
ORTRuntime >> intFrom: aBlock [
	"The int, or the value of an enumeration, that a call writes where the argument of the block points."

	| out |
	out := ByteArray new: 4.
	aBlock value: out.
	^ out int32AtOffset: 0
]

{ #category : 'testing' }
ORTRuntime >> isValid [
	"My addresses mean nothing once the image was saved and started again."

	^ workingSession == Smalltalk session
]

{ #category : 'values' }
ORTRuntime >> itemAt: anIndex of: anAddress to: anOutput [
	"Copy one of the values that a native sequence or map holds, the first one at 0. The copy is to be released."

	self call: 'GetValue' with: {
			anAddress.
			anIndex.
			allocator.
			anOutput }
]

{ #category : 'accessing' }
ORTRuntime >> library [

	^ library
]

{ #category : 'values' }
ORTRuntime >> makeValue: aKind from: addresses [
	"The address of a native sequence or map made of these values. It shares their memory: each of them still has to be released."

	^ self addressFrom: [ :out |
			  self call: 'CreateValue' with: {
					  (self pointersTo: addresses).
					  addresses size.
					  (ORTApiDeclarations valueOf: aKind in: 'ONNXType').
					  out } ]
]

{ #category : 'accessing' }
ORTRuntime >> openingQueue [
	"Where the openings of models wait for their turn."

	^ openingQueue
]

{ #category : 'ownership' }
ORTRuntime >> own: aCreation releasedBy: aName named: aString for: anObject [
	"A handle on the native object whose address the block answers. The object is released when the handle is, or when its owner is garbage collected."

	^ self complete: [
			  | handle |
			  handle := ORTHandle new
				            runtime: self
				            address: aCreation value
				            releaser: aName
				            description: aString;
				            yourself.
			  handle releaseAfter: anObject.
			  handle ]
]

{ #category : 'strings' }
ORTRuntime >> pathFrom: aFile [
	"A path as the C API wants it: in UTF-16 on Windows, in UTF-8 elsewhere."

	OSPlatform current isWindows ifFalse: [ ^ self cStringFrom: aFile fullName ].
	^ (ZnUTF16Encoder new
		   beLittleEndian;
		   encodeString: (aFile fullName copyWith: Character null)) asByteArray
]

{ #category : 'strings' }
ORTRuntime >> pointersTo: addresses [
	"An array of pointers. Nil when there are none."

	| pointers |
	addresses ifEmpty: [ ^ nil ].
	pointers := ByteArray new: addresses size * ExternalAddress wordSize.
	addresses withIndexDo: [ :address :index | pointers pointerAt: index - 1 * ExternalAddress wordSize + 1 put: address ].
	^ pointers
]

{ #category : 'accessing' }
ORTRuntime >> runQueue [
	"Where the runs of #runAsync: and #evaluateAsync: wait for their turn."

	^ runQueue
]

{ #category : 'calling' }
ORTRuntime >> sizeFrom: aBlock [
	"The size_t that a call writes where the argument of the block points."

	| out |
	out := ByteArray new: 8.
	aBlock value: out.
	^ out uint64AtOffset: 0
]

{ #category : 'initialization' }
ORTRuntime >> startOn: aLibrary [
	"The environment lives as long as the process. It writes nothing on the standard error: what goes wrong is signaled."

	| level |
	library := aLibrary.
	table := aLibrary table.
	version := aLibrary version.
	level := ORTApiDeclarations valueOf: 'ORT_LOGGING_LEVEL_FATAL' in: 'OrtLoggingLevel'.
	environment := self addressFrom: [ :out |
			               self call: 'CreateEnv' with: {
					               level.
					               (self cStringFrom: 'Pharo').
					               out } ].
	self call: 'DisableTelemetryEvents' with: { environment }.
	allocator := self addressFrom: [ :out | self call: 'GetAllocatorWithDefaultOptions' with: { out } ]
]

{ #category : 'calling' }
ORTRuntime >> stringFrom: aBlock [
	"The string that a call allocates, copied and freed. Nil when there is none."

	| address |
	^ [
		  self complete: [ address := self addressFrom: aBlock ].
		  address isNull
			  ifTrue: [ nil ]
			  ifFalse: [ ORTInvalidStringError decodeCString: address ] ] ensure: [
			  (address isNil or: [ address isNull ]) ifFalse: [
					  self call: 'AllocatorFree' with: {
							  allocator.
							  address } ] ]
]

{ #category : 'accessing' }
ORTRuntime >> table [

	^ table
]

{ #category : 'accessing' }
ORTRuntime >> table: aFunctionTable [
	"Call through another table, such as one that counts the calls."

	table := aFunctionTable
]

{ #category : 'calling' }
ORTRuntime >> use: aCreation releasedBy: aName during: aBlock [
	"Evaluate the block with the address of an object that lives only as long. Nobody else knows the object, so other processes can make native calls meanwhile."

	| address |
	^ [
		  self complete: [ address := self addressFrom: aCreation ].
		  aBlock value: address ] ensure: [ address ifNotNil: [ self call: aName with: { address } ] ]
]

{ #category : 'values' }
ORTRuntime >> useItemAt: anIndex of: anAddress during: aBlock [
	"Evaluate the block with a copy of one of the values that a native sequence or map holds. The copy lives only as long."

	^ self use: [ :out | self itemAt: anIndex of: anAddress to: out ] releasedBy: 'ReleaseValue' during: aBlock
]

{ #category : 'accessing' }
ORTRuntime >> version [
	"The version of the release that I run, such as 1.32.0. Its file may have changed since."

	^ version
]

{ #category : 'strings' }
ORTRuntime >> withCStrings: aCollection do: aBlock [
	"Evaluate the block with an array of pointers to C strings, which are alive until I return. Nil when there are no strings."

	| strings answer |
	strings := self cStringArrayFrom: aCollection.
	answer := aBlock value: strings key.
	strings value: nil.
	^ answer
]
