"
I am a value in the memory of ONNX Runtime: what a run takes, and what it answers. I am a tensor, a sequence, a map, or the absence of an optional value.

Close me when you no longer need me: my memory is not in the image. Once I am closed, asking for what I hold signals an ORTClosedError, and so does closing me again. If you forget, the garbage collector releases my memory some time later. What #asPharoValue answered is a copy, and stays.

Example:

	results := session run: { 'x' -> tensor }.
	results collect: [ :each | each asPharoValue ].
	results do: [ :each | each close ]

Instance variables:
- handle: the ORTHandle of my native value
"
Class {
	#name : 'ORTValue',
	#superclass : 'Object',
	#instVars : [
		'handle'
	],
	#category : 'ONNXRuntime-Values',
	#package : 'ONNXRuntime',
	#tag : 'Values'
}

{ #category : 'testing' }
ORTValue class >> isAbstract [

	^ self == ORTValue
]

{ #category : 'instance creation' }
ORTValue class >> onAddress: anAddress of: aRuntime declaredAs: aValueType [
	"What a run answered, where the model declares this type. The new object takes the native value, which is released when nothing can be made of it. One handle owns the value from the beginning, so that it is released once, whoever does it. The caller sends this in ORTRuntime>>#complete:."

	| handle reader |
	handle := ORTHandle new
		          runtime: aRuntime
		          address: anAddress
		          releaser: 'ReleaseValue'
		          description: 'value';
		          yourself.
	reader := ORTTypeReader on: aRuntime.
	^ [
		  (reader hasValueAt: anAddress)
			  ifTrue: [ (reader typeOfValueAt: anAddress) valueOn: handle ]
			  ifFalse: [
					  handle release.
					  ORTAbsentValue of: aValueType ] ] ifCurtailed: [ handle releaseIfOpen ]
]

{ #category : 'calling' }
ORTValue >> addressFor: aRuntime [
	"My address for a call of this runtime. The caller holds its mutex."

	handle runtime == aRuntime ifTrue: [ ^ handle readAddress ].
	self withAddress: [ :address :runtime | address ].
	ORTInvalidValueError signal:
		('This {1} was made by another library. Values of two libraries cannot be used together.' format: { self kind })
]

{ #category : 'converting' }
ORTValue >> asPharoValue [
	"A copy of what I hold in Pharo objects: arrays, dictionaries, numbers and strings. They stay when I am closed."

	self subclassResponsibility
]

{ #category : 'closing' }
ORTValue >> close [
	"Release my memory. After that I hold nothing, and closing me again is an error."

	handle release
]

{ #category : 'closing' }
ORTValue >> closeAfter: aBlock [
	"Evaluate the block with me, then close me, unless the block did it."

	^ [ aBlock value: self ] ensure: [ self closeIfOpen ]
]

{ #category : 'closing' }
ORTValue >> closeIfOpen [
	"Release my memory, unless it is gone already."

	handle releaseIfOpen
]

{ #category : 'calling' }
ORTValue >> handleFor: aRuntime [
	"What a run of this runtime holds, so that it keeps my memory when I am closed before its end. The caller holds the mutex of the runtime."

	self addressFor: aRuntime.
	^ handle
]

{ #category : 'testing' }
ORTValue >> isAbsent [
	"Whether I am an optional value that is absent."

	^ false
]

{ #category : 'closing' }
ORTValue >> isClosed [
	"Whether my memory is gone: I was closed, or the image was started again."

	^ handle isOpen not
]

{ #category : 'private' }
ORTValue >> kind [
	"What I am, for the messages of errors."

	self subclassResponsibility
]

{ #category : 'private' }
ORTValue >> own: aCreation of: aRuntime [
	"The block answers the address of a new native value."

	handle := aRuntime
		          own: aCreation
		          releasedBy: 'ReleaseValue'
		          named: self kind
		          for: self
]

{ #category : 'printing' }
ORTValue >> printContentOn: aStream [

	aStream nextPutAll: self valueType description
]

{ #category : 'printing' }
ORTValue >> printOn: aStream [

	super printOn: aStream.
	handle ifNil: [ ^ self ].
	aStream nextPut: $(.
	self printContentOn: aStream.
	self isClosed ifTrue: [ aStream nextPutAll: ' closed' ].
	aStream nextPut: $)
]

{ #category : 'calling' }
ORTValue >> sharedAddressFor: aRuntime [

	| address |
	address := self addressFor: aRuntime.
	handle share.
	^ address
]

{ #category : 'calling' }
ORTValue >> storageFor: aRuntime [
	"Check the library and lifetime, even for an output with no valid result."

	handle runtime == aRuntime ifFalse: [ ORTInvalidValueError signal: 'This value was made by another library' ].
	handle address.
	^ handle
]

{ #category : 'private' }
ORTValue >> take: aHandle [
	"The native value of this handle is mine from now on."

	handle := aHandle.
	handle description: self kind.
	handle releaseAfter: self
]

{ #category : 'accessing' }
ORTValue >> valueType [
	"My ORTValueType. It says what I am, not what a model declares: it is never optional, except the one of an absent value."

	self subclassResponsibility
]

{ #category : 'calling' }
ORTValue >> withAddress: aBlock [
	"Evaluate the block with my address and my runtime. When another process closes me meanwhile, my memory stays until the block returns."

	^ handle holdDuring: aBlock
]
