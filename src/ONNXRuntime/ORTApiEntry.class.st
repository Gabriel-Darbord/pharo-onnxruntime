"
I describe one entry of a function table of ONNX Runtime: a function pointer at a position. I check the arguments of a call before it is made, so that a wrong one is an error and not a crash.

My types are words, as ORTHeaderReader writes them:
- int32, uint32, int64, uint64, float, bool: a value
- *: a pointer to something of no known size: a C string, an object of the runtime, bytes
- *4, *8: a pointer to one or more items of that many bytes, often where the function writes its answer
- void, status: what the function returns; a status is a pointer that is null when all went well

Example:

	(ORTApiEntry named: 'CreateEnv') position. ""3""

Instance variables:
- name: the name of the function in the header
- position: how many entries come before me in the table
- returnType: a word
- argumentTypes: an array of words
"
Class {
	#name : 'ORTApiEntry',
	#superclass : 'Object',
	#instVars : [
		'name',
		'position',
		'returnType',
		'argumentTypes'
	],
	#classInstVars : [
		'api',
		'base'
	],
	#category : 'ONNXRuntime-Native',
	#package : 'ONNXRuntime',
	#tag : 'Native'
}

{ #category : 'accessing' }
ORTApiEntry class >> api [

	^ api ifNil: [ api := self readFrom: ORTApiDeclarations entries ]
]

{ #category : 'accessing' }
ORTApiEntry class >> base [

	^ base ifNil: [ base := self readFrom: ORTApiDeclarations baseEntries ]
]

{ #category : 'accessing' }
ORTApiEntry class >> named: aName [
	"The entry of the struct OrtApi with this name."

	^ self api at: aName ifAbsent: [ ORTError signal: 'The C API has no function named ' , aName ]
]

{ #category : 'private' }
ORTApiEntry class >> readFrom: aString [

	| entries |
	entries := Dictionary new.
	aString lines withIndexDo: [ :line :index |
			| words |
			words := line substrings: ' '.
			entries at: words first put: (self new
					 name: words first
					 position: index - 1
					 returnType: words second
					 argumentTypes: (words allButFirst: 2)) ].
	^ entries
]

{ #category : 'class initialization' }
ORTApiEntry class >> reset [
	"Forget what I read: the declarations were written again."

	api := base := nil
]

{ #category : 'accessing' }
ORTApiEntry >> argumentTypes [

	^ argumentTypes
]

{ #category : 'calling' }
ORTApiEntry >> definition [
	"What the FFI needs to know to call me."

	^ TFFunctionDefinition
		  parameterTypes: (argumentTypes collect: [ :each | self ffiTypeOf: each ])
		  returnType: (self ffiTypeOf: returnType)
]

{ #category : 'calling' }
ORTApiEntry >> ffiTypeOf: aType [

	(aType = 'status' or: [ aType beginsWith: '*' ]) ifTrue: [ ^ TFBasicType pointer ].
	aType = 'void' ifTrue: [ ^ TFBasicType void ].
	aType = 'bool' ifTrue: [ ^ TFBasicType uint8 ].
	aType = 'float' ifTrue: [ ^ TFBasicType float ].
	^ (self integerTypes at: aType) first
]

{ #category : 'calling' }
ORTApiEntry >> integerTypes [
	"For each type, how the FFI passes it and the values it holds."

	^ {
		  ('int32' -> {
			   TFBasicType sint32.
			   (-1 << 31).
			   (1 << 31 - 1) }).
		  ('uint32' -> {
			   TFBasicType uint32.
			   0.
			   (1 << 32 - 1) }).
		  ('int64' -> {
			   TFBasicType sint64.
			   (-1 << 63).
			   (1 << 63 - 1) }).
		  ('uint64' -> {
			   TFBasicType uint64.
			   0.
			   (1 << 64 - 1) }) } asDictionary
]

{ #category : 'calling' }
ORTApiEntry >> marshall: aCollection [
	"The arguments as the FFI wants them. What it cannot take safely is an error."

	aCollection size = argumentTypes size ifFalse: [
			ORTError signal: ('{1} takes {2} arguments, not {3}' format: {
						 name.
						 argumentTypes size.
						 aCollection size }) ].
	^ aCollection asArray with: argumentTypes collect: [ :argument :type |
			  (type beginsWith: '*')
				  ifTrue: [ self pointer: argument to: type ]
				  ifFalse: [ self value: argument as: type ] ]
]

{ #category : 'accessing' }
ORTApiEntry >> name [

	^ name
]

{ #category : 'initialization' }
ORTApiEntry >> name: aName position: aNumber returnType: aType argumentTypes: aCollection [

	name := aName.
	position := aNumber.
	returnType := aType.
	argumentTypes := aCollection
]

{ #category : 'calling' }
ORTApiEntry >> pointer: anArgument to: aType [
	"A byte array is pinned in memory by #tfPointerAddress; the caller keeps it until the call is over."

	(anArgument isNil or: [ anArgument isMemberOf: ExternalAddress ]) ifTrue: [ ^ anArgument tfPointerAddress ].
	(anArgument isMemberOf: ByteArray) ifFalse: [ self refuse: anArgument as: aType ].
	(aType size > 1 and: [ anArgument size < aType second digitValue ]) ifTrue: [ self refuse: anArgument as: aType ].
	^ anArgument tfPointerAddress
]

{ #category : 'accessing' }
ORTApiEntry >> position [

	^ position
]

{ #category : 'printing' }
ORTApiEntry >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: name;
		nextPut: $)
]

{ #category : 'calling' }
ORTApiEntry >> refuse: anArgument as: aType [

	ORTError signal: ('{1} cannot take {2} as {3}' format: {
				 name.
				 anArgument printString.
				 aType })
]

{ #category : 'accessing' }
ORTApiEntry >> returnType [

	^ returnType
]

{ #category : 'testing' }
ORTApiEntry >> returnsStatus [

	^ returnType = 'status'
]

{ #category : 'calling' }
ORTApiEntry >> value: anArgument as: aType [

	aType = 'float' ifTrue: [ ^ anArgument asFloat ].
	aType = 'bool' ifTrue: [ ^ anArgument asBit ].
	(anArgument isInteger and: [ anArgument between: (self integerTypes at: aType) second and: (self integerTypes at: aType) third ])
		ifFalse: [ self refuse: anArgument as: aType ].
	^ anArgument
]
