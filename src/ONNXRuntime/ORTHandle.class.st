"
I own one object of ONNX Runtime and release it once. After that, and after the image was started again, asking for my address is an error: nobody can use memory that is gone.

An object that nobody closes does not leak: I am its finalizer, and release the native object when the garbage collector finds that nobody uses its owner.

Who uses the native object while other processes make native calls holds me: a run that goes on while the image works, or a process that reads a large value. When I am released during that time, I am closed at once for everybody, but the native object lives until the last of them lets go of me.

Example, how a tensor keeps its OrtValue. The block makes the native object and answers its address:

	handle := ORTRuntime current own: [ self createNativeTensor ] releasedBy: 'ReleaseValue' named: 'tensor' for: aTensor.
	handle address.
	handle release

Instance variables:
- runtime: the ORTRuntime that made the object
- address: where the object is, or nil once released
- releaser: the name of the function that releases it
- description: what my owner is, for the messages of my errors
- holds: how many runs and readers use the object now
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
		'deferred',
		'writeState'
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

{ #category : 'holding' }
ORTHandle >> beginWrite [

	self checkWritable.
	writeState := #writing.
	holds := 1.
	^ address
]

{ #category : 'holding' }
ORTHandle >> checkWritable [

	self address.
	writeState ifNil: [ ORTInvalidValueError signal: 'Use an unshared numeric tensor created from Pharo data' ].
	holds = 0 ifFalse: [ ORTInvalidValueError signal: 'This buffer is in use' ]
]

{ #category : 'initialization' }
ORTHandle >> description: aString [

	description := aString
]

{ #category : 'holding' }
ORTHandle >> enableWriting [

	writeState := #ready
]

{ #category : 'holding' }
ORTHandle >> endWrite: success [

	writeState := success
		              ifTrue: [ #ready ]
		              ifFalse: [ #invalid ].
	self letGo
]

{ #category : 'finalization' }
ORTHandle >> finalize [
	"My owner was garbage collected, perhaps after it was closed."

	self releaseIfOpen
]

{ #category : 'holding' }
ORTHandle >> hold [
	"Keep the native object alive until #letGo, also when I am released before. Answer its address. The caller holds the mutex of the runtime, and lets go even when it is terminated."

	| held |
	held := self readAddress.
	holds := holds + 1.
	^ held
]

{ #category : 'holding' }
ORTHandle >> holdDuring: aBlock [
	"Evaluate the block with my address and my runtime. Other processes can make native calls meanwhile, and release me: then the native object lives until the block returns."

	| held |
	^ [
		  runtime complete: [ runtime critical: [ held := self hold ] ].
		  aBlock value: held value: runtime ] ensure: [ held ifNotNil: [ self letGo ] ]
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
	"One of those that held me needs me no more. The last one releases what was released in the meantime. After the image was started again, there is nothing left to release."

	runtime complete: [
			runtime critical: [
					| released |
					holds := holds - 1.
					(holds = 0 and: [ deferred isNotNil ]) ifTrue: [
							released := deferred.
							deferred := nil.
							runtime isValid ifTrue: [ self releaseNative: released ] ] ] ]
]

{ #category : 'holding' }
ORTHandle >> readAddress [

	| current |
	current := self address.
	writeState = #writing ifTrue: [ ORTInvalidValueError signal: 'This buffer is being written' ].
	writeState = #invalid ifTrue: [ ORTInvalidValueError signal: 'This output has no valid result. Refill it or run again' ].
	^ current
]

{ #category : 'releasing' }
ORTHandle >> release [
	"Release the native object, or leave that to the last one that holds it. The second time is an error, as any other use."

	runtime complete: [
			runtime critical: [
					| released |
					released := self address.
					address := nil.
					holds = 0
						ifTrue: [ self releaseNative: released ]
						ifFalse: [ deferred := released ] ] ]
]

{ #category : 'finalization' }
ORTHandle >> releaseAfter: anObject [
	"This object owns me from now on: once it is garbage collected, I release the native object. When I am registered twice, the second time does nothing."

	ORTMutex insist: [ FinalizationRegistry default add: anObject finalizer: self ]
]

{ #category : 'releasing' }
ORTHandle >> releaseIfOpen [
	"Release the native object, unless it is gone already."

	runtime critical: [ self isOpen ifTrue: [ self release ] ]
]

{ #category : 'private' }
ORTHandle >> releaseNative: released [

	runtime call: releaser with: { released }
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

{ #category : 'holding' }
ORTHandle >> share [
	"Under the runtime mutex, after a sequence or native result can retain my storage. A worker can finish after my owner closed me."

	writeState = #ready ifTrue: [ writeState := nil ]
]
