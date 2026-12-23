"
I own one object of ONNX Runtime and release it once. After that, and after the image was started again, asking for my address is an error: nobody can use memory that is gone.

An object that nobody closes does not leak: I am its finalizer, and release the native object when the garbage collector finds that nobody uses its owner.

A run that goes on while the image works holds me. When I am released during that time, I am closed at once for everybody, but the native object lives until the last run lets go of me.

Example, how a tensor keeps its OrtValue:

	handle := ORTRuntime current own: anAddress releasedBy: 'ReleaseValue' named: 'tensor' for: aTensor.
	handle address.
	handle release

Instance variables:
- runtime: the ORTRuntime that made the object
- address: where the object is, or nil once released
- releaser: the name of the function that releases it
- description: what my owner is, for the messages of my errors
- holds: how many runs use the object now
- deferred: the address to release after the last of them, or nil
"
Class {
	#name : 'ORTHandle',
	#superclass : 'Object',
	#instVars : [
		'runtime',
		'address',
		'releaser',
		'description',
		'holds',
		'deferred'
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

{ #category : 'holding' }
ORTHandle >> hold [
	"Keep the native object alive until #letGo, also when I am released before. The caller holds the mutex of the runtime."

	self address.
	holds := holds + 1
]

{ #category : 'initialization' }
ORTHandle >> initialize [

	super initialize.
	holds := 0
]

{ #category : 'testing' }
ORTHandle >> isOpen [

	^ address isNotNil and: [ runtime isValid ]
]

{ #category : 'holding' }
ORTHandle >> letGo [
	"The run that held me is over. The last one releases what was released in the meantime. After the image was started again, there is nothing left to release."

	runtime critical: [
			| released |
			holds := holds - 1.
			(holds = 0 and: [ deferred isNotNil ]) ifTrue: [
					released := deferred.
					deferred := nil.
					runtime isValid ifTrue: [ runtime call: releaser with: { released } ] ] ]
]

{ #category : 'releasing' }
ORTHandle >> release [
	"Release the native object, or leave that to the last run that uses it. The second time is an error, as any other use."

	runtime critical: [
			| released |
			released := self address.
			address := nil.
			holds = 0
				ifTrue: [ runtime call: releaser with: { released } ]
				ifFalse: [ deferred := released ] ]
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
