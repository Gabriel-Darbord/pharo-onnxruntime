"
I own one object of ONNX Runtime and release it once. After that, and after the image was started again, asking for my address is an error: nobody can use memory that is gone.

An object that nobody closes does not leak: I am its finalizer, and release the native object when the garbage collector finds that nobody uses its owner.

Example, how a tensor keeps its OrtValue:

	handle := ORTRuntime current own: anAddress releasedBy: 'ReleaseValue' named: 'tensor' for: aTensor.
	handle address.
	handle release

Instance variables:
- runtime: the ORTRuntime that made the object
- address: where the object is, or nil once released
- releaser: the name of the function that releases it
- description: what my owner is, for the messages of my errors
"
Class {
	#name : 'ORTHandle',
	#superclass : 'Object',
	#instVars : [
		'runtime',
		'address',
		'releaser',
		'description'
	],
	#category : 'ONNXRuntime-Native',
	#package : 'ONNXRuntime',
	#tag : 'Native'
}

{ #category : 'accessing' }
ORTHandle >> address [
	"The address, for a call made in the same ORTRuntime>>#critical:."

	address ifNil: [ ORTClosedError signal: ('This {1} is closed.' format: { description }) ].
	runtime isValid ifFalse: [
		ORTClosedError signal: ('This {1} was opened before the image was started again: its memory is gone.' format: { description }) ].
	^ address
]

{ #category : 'finalization' }
ORTHandle >> finalize [
	"My owner was garbage collected, perhaps after it was closed."

	self releaseIfOpen
]

{ #category : 'testing' }
ORTHandle >> isOpen [

	^ address isNotNil and: [ runtime isValid ]
]

{ #category : 'releasing' }
ORTHandle >> release [
	"Release the native object. The second time is an error, as any other use."

	runtime critical: [
			| released |
			released := self address.
			address := nil.
			runtime call: releaser with: { released } ]
]

{ #category : 'releasing' }
ORTHandle >> releaseIfOpen [
	"Release the native object, unless it is gone already."

	runtime critical: [ self isOpen ifTrue: [ self release ] ]
]

{ #category : 'accessing' }
ORTHandle >> runtime [

	^ runtime
]

{ #category : 'initialization' }
ORTHandle >> runtime: aRuntime address: anAddress releaser: aName description: aString [

	runtime := aRuntime.
	address := anAddress.
	releaser := aName.
	description := aString
]
