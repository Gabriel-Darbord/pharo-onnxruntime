"
I check what happens to a session and to a tensor when the image is saved and started again. A unit test cannot do that, so I work in two steps, each in its own process:

	pharo copy.image eval --save ""ORTRestartCheck prepare""
	pharo copy.image eval ""ORTRestartCheck verify""

Give me a copy of an image: the first step saves it.

Class-side variables:
- session, tensor: open when the image is saved
- file: the model of the session
"
Class {
	#name : 'ORTRestartCheck',
	#superclass : 'Object',
	#classInstVars : [
		'session',
		'tensor',
		'file'
	],
	#category : 'ONNXRuntime-Tests-Support',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Support'
}

{ #category : 'checking' }
ORTRestartCheck class >> prepare [
	"Open a session and a tensor, and leave them open for the save."

	file := FileLocator temp asFileReference / (UUID new asString , '.onnx').
	file binaryWriteStreamDo: [ :stream | stream nextPutAll: ORTTestModels arithmetic ].
	session := ORTSession onFile: file.
	tensor := ORTTensor from: #( #( 1 2 ) ) type: #float.
	self run.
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

{ #category : 'checking' }
ORTRestartCheck class >> verify [
	"Everything from before signals an error, and the session opens its file again."

	(session isClosed and: [ tensor isClosed ]) ifFalse: [ self error: 'The image was not started again' ].
	self refusedUse: [ tensor values ].
	self refusedUse: [ tensor close ].
	self refusedUse: [ session metadata ].
	self refusedUse: [ session close ].
	self refusedUse: [ self run ].
	session reopen.
	self refusedUse: [ self run ].
	tensor := ORTTensor from: #( #( 1 2 ) ) type: #float.
	self run.
	tensor close.
	session close.
	file ensureDelete.
	tensor := session := file := nil.
	3 timesRepeat: [ Smalltalk garbageCollect ].
	^ 'The restart check passed'
]
