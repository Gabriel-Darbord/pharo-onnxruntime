"
I check what happens to a session and to its values when the image is saved and started again. A unit test cannot do that, so I work in two steps, each in its own process:

	pharo copy.image eval --save ""ORTRestartCheck prepare""
	pharo copy.image eval ""ORTRestartCheck verify""

Give me a copy of an image: the first step saves it.

Class-side variables:
- session, tensor: open when the image is saved
- nested: the results of a run that answered a sequence, maps and an absent value, and the values that it took, all open too
- file: the model of the session
"
Class {
	#name : 'ORTRestartCheck',
	#superclass : 'Object',
	#classInstVars : [
		'session',
		'tensor',
		'file',
		'nested'
	],
	#category : 'ONNXRuntime-Tests-Support',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Support'
}

{ #category : 'checking' }
ORTRestartCheck class >> prepare [
	"Open a session and values, and leave them open for the save."

	file := FileLocator temp asFileReference / (UUID new asString , '.onnx').
	file binaryWriteStreamDo: [ :stream | stream nextPutAll: ORTTestModels arithmetic ].
	session := ORTSession onFile: file.
	tensor := ORTTensor from: #( #( 1 2 ) ) type: #float.
	self run.
	nested := self runNested.
	nested do: [ :each | each asPharoValue ].
	^ 'Ready to be saved and started again'
]

{ #category : 'checking' }
ORTRestartCheck class >> refusedUse: aBlock [

	[ aBlock value ]
		on: ORTClosedError
		do: [ :error | ^ self ].
	self error: 'Something from before the restart was used'
]

{ #category : 'checking' }
ORTRestartCheck class >> run [

	| results |
	results := session run: {
			           ('a' -> tensor).
			           ('b' -> tensor) }.
	[ (results at: 'sum') values = #( 2.0 4.0 ) ifFalse: [ self error: 'The model answered something else' ] ] ensure: [
		results do: [ :each | each close ] ]
]

{ #category : 'private' }
ORTRestartCheck class >> runNested [
	"A value of each kind, all open: the ones made here, and the ones that a run answered."

	| pair sequence map results maps |
	pair := ORTTensor from: #( 1 2 ) type: #float.
	sequence := ORTSequence withAll: { pair }.
	map := ORTMap from: { ('a' -> 1) } asDictionary keyType: #string valueType: #float.
	results := ORTSession onBytes: ORTTestModels optionals do: [ :each |
			           each run: {
					           ('pair' -> nil).
					           ('several' -> sequence) } ].
	maps := ORTSession onBytes: ORTTestModels scoresByClass do: [ :each | each run: { ('scores' -> tensor) } outputs: #( 'byName' ) ].
	^ {
		  pair.
		  sequence.
		  map } , results values asArray , maps values asArray
]

{ #category : 'checking' }
ORTRestartCheck class >> verify [
	"Everything from before signals an error, and the session opens its file again."

	(session isClosed and: [ tensor isClosed ]) ifFalse: [ self error: 'The image was not started again' ].
	self refusedUse: [ tensor values ].
	self refusedUse: [ tensor close ].
	self refusedUse: [ session metadata ].
	self refusedUse: [ session close ].
	self refusedUse: [ self run ].
	self verifyNested.
	session reopen.
	self refusedUse: [ self run ].
	tensor := ORTTensor from: #( #( 1 2 ) ) type: #float.
	self run.
	self runNested do: [ :each |
			each asPharoValue.
			each close ].
	tensor close.
	session close.
	file ensureDelete.
	tensor := session := file := nested := nil.
	3 timesRepeat: [ Smalltalk garbageCollect ].
	^ 'The restart check passed'
]

{ #category : 'private' }
ORTRestartCheck class >> verifyNested [
	"Only the absent value holds no memory."

	| absent |
	absent := nested select: [ :each | each isAbsent ].
	absent size = 1 ifFalse: [ self error: 'One of the values was absent' ].
	(nested copyWithoutAll: absent) do: [ :each |
			each isClosed ifFalse: [ self error: 'A value is open after the restart' ].
			self refusedUse: [ each asPharoValue ].
			self refusedUse: [ each withAddress: [ :address :runtime | address ] ].
			self refusedUse: [ each close ] ]
]
