"
I am ONNX Runtime loaded in this process: its function table, its environment and its default allocator. There is one current instance, made at the first use, and made again after the image was started again.

I make every native call, one at a time: a call and the checks before it run in #critical:, so that no other process closes a tensor or a session between the check and the call.

The official builds of ONNX Runtime send usage events to Microsoft. I turn this off before I load the library.

Example:

	ORTRuntime current version. ""'1.32.0'""

Instance variables:
- library: the ORTLibrary I come from
- version: the version of the release, read when I was loaded
- table: the functions of the C API
- environment: the address of the OrtEnv
- allocator: the address of the default OrtAllocator
- mutex: held during every native call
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
		'version'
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

	currentMutex := Mutex new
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

{ #category : 'values' }
ORTRuntime >> countItemsOf: anAddress [
	"How many values a native sequence or map holds. A map holds two: its keys and its values."

	^ self sizeFrom: [ :out |
			  self call: 'GetValueCount' with: {
					  anAddress.
					  out } ]
]

{ #category : 'calling' }
ORTRuntime >> critical: aBlock [
	"Evaluate the block while no other process makes a native call, closes a tensor or closes a session."

	^ mutex critical: aBlock
]

{ #category : 'accessing' }
ORTRuntime >> environment [

	^ environment
]

{ #category : 'initialization' }
ORTRuntime >> initialize [

	super initialize.
	mutex := Mutex new.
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

{ #category : 'ownership' }
ORTRuntime >> own: anAddress releasedBy: aName named: aString for: anObject [
	"A handle on a native object, which is released when the handle is, or when its owner is garbage collected."

	| handle |
	handle := ORTHandle new
		          runtime: self
		          address: anAddress
		          releaser: aName
		          description: aString;
		          yourself.
	FinalizationRegistry default add: anObject finalizer: handle.
	^ handle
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

	^ self critical: [
			  | address |
			  address := self addressFrom: aBlock.
			  address isNull
				  ifTrue: [ nil ]
				  ifFalse: [
						  [ ORTInvalidStringError decodeCString: address ] ensure: [
								  self call: 'AllocatorFree' with: {
										  allocator.
										  address } ] ] ]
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
	"Evaluate the block with the address of an object that lives only as long."

	^ self critical: [
			  | address |
			  address := self addressFrom: aCreation.
			  [ aBlock value: address ] ensure: [ self call: aName with: { address } ] ]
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
	"Evaluate the block with an array of pointers to C strings, all copied into one byte array. Nil when there are no strings.
	That array stays where it is, and alive, until I return."

	| content offsets pointers start |
	aCollection ifEmpty: [ ^ aBlock value: nil ].
	offsets := OrderedCollection new: aCollection size.
	content := ByteArray streamContents: [ :stream |
			           aCollection do: [ :each |
					           offsets add: stream position.
					           stream nextPutAll: (self cStringFrom: each) ] ].
	start := content tfPointerAddress asInteger.
	pointers := ByteArray new: offsets size * ExternalAddress wordSize.
	offsets withIndexDo: [ :offset :index | pointers uint64AtOffset: index - 1 * ExternalAddress wordSize put: start + offset ].
	^ aBlock value: pointers
]
