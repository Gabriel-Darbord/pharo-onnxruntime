"
I check what happens to a session, to its values and to its runs when the image is saved, started again or left. A unit test cannot do that, so I work in steps, each in its own process. scripts/check_restart.sh starts them, on a copy of an image, with a time limit:

	pharo copy.image eval --save ""ORTRestartCheck prepare""
	pharo copy.image eval ""ORTRestartCheck verify""

	pharo copy.image eval ""ORTRestartCheck saveAndGoOn""
	pharo copy.image eval ""1 minute wait. Smalltalk exit: 1""

	pharo copy.image eval ""ORTRestartCheck leaveBy: [ Smalltalk snapshot: false andQuit: true ]""

The first and the third one save the copy. The third one goes on in the fourth process, where the saved image was: at the end of #saveAndGoOn.

Class-side variables:
- session, tensor: open when the image is saved
- nested: the results of a run that answered a sequence, maps and an absent value, and the values that it took, all open too
- file: the model of the session
- product: a session with a model that would run for days
- ended: a run with native results that nobody closed
- unfinished: a run that was cancelled long before the save, one that ONNX Runtime works on during the save, two in the queue, the opening of a model that goes on during the save, and one that waits for its turn
"
Class {
	#name : 'ORTRestartCheck',
	#superclass : 'Object',
	#classInstVars : [
		'session',
		'tensor',
		'file',
		'nested',
		'product',
		'ended',
		'unfinished',
		'binding',
		'buffer',
		'sparse'
	],
	#category : 'ONNXRuntime-Tests-Support',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Support'
}

{ #category : 'private' }
ORTRestartCheck class >> checkBindingAfterSave [

	[
		buffer values.
		self error: 'A cancelled run exposed its output' ]
		on: ORTInvalidValueError
		do: [ :error | error return ].
	(binding evaluateAsync wait at: 'sum') = #( #( 2 4 ) ) ifFalse: [ self error: 'Binding did not survive the save' ].
	sparse values = #( 1 ) ifFalse: [ self error: 'Sparse data changed' ].
	binding close.
	buffer close.
	sparse close
]

{ #category : 'private' }
ORTRestartCheck class >> endlessProduct [

	^ {
		  ('steps' -> 1000000000000).
		  ('x' -> #( #( 0.1 0.2 ) #( 0.3 0.4 ) )) }
]

{ #category : 'checking' }
ORTRestartCheck class >> leaveBy: aBlock [
	"The block ends the process while ONNX Runtime works."

	session := ORTSession onBytes: ORTTestModels arithmetic.
	tensor := ORTTensor from: #( #( 1 2 ) ) type: #float.
	self startWork.
	self say: 'Leaving during a run'.
	aBlock value.
	self error: 'The process went on'
]

{ #category : 'checking' }
ORTRestartCheck class >> prepare [
	"Open a session and values, start runs, and leave them all for the save."

	file := FileLocator temp asFileReference / (UUID new asString , '.onnx').
	file binaryWriteStreamDo: [ :stream | stream nextPutAll: ORTTestModels arithmetic ].
	session := ORTSession onFile: file.
	tensor := ORTTensor from: #( #( 1 2 ) ) type: #float.
	self run.
	nested := self runNested.
	nested do: [ :each | each asPharoValue ].
	self startWork.
	^ 'Ready to be saved and started again'
]

{ #category : 'private' }
ORTRestartCheck class >> prepareBinding [

	binding := session binding.
	buffer := ORTTensor from: #( #( 0 0 ) ) type: #float.
	sparse := (ORTSparseData
		           coo: #( 2 2 )
		           type: #float
		           values: #( 1 )
		           pairs: #( 1 0 )) asNative.
	binding
		bindInput: 'a' to: tensor;
		bindInput: 'b' to: tensor;
		bindOutput: 'sum' to: buffer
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
ORTRestartCheck class >> saveAndGoOn [
	"Save the image during a run, and go on. The saved image goes on from the same place when it is started, with all that is closed then."

	| before |
	self prepare.
	before := Smalltalk session.
	Smalltalk snapshot: true andQuit: false.
	Smalltalk session == before ifFalse: [
			self say: self verify.
			Smalltalk exit: 0 ].
	(session isClosed or: [ tensor isClosed or: [ product isClosed ] ]) ifTrue: [ self error: 'The save closed something' ].
	self run.
	self verifyWork.
	self checkBindingAfterSave.
	ended discard.
	product close.
	^ 'The process went on after the save'
]

{ #category : 'private' }
ORTRestartCheck class >> say: aString [

	Stdio stdout
		nextPutAll: aString;
		lf;
		flush
]

{ #category : 'private' }
ORTRestartCheck class >> startWork [
	"The work that is under way when the image is saved or left."

	| cancelled running rows |
	product := ORTSession onBytes: ORTTestModels repeatedProduct.
	cancelled := self started: (product evaluateAsync: self endlessProduct).
	cancelled cancel.
	cancelled awaitEnd.
	rows := {
		        ('a' -> tensor).
		        ('b' -> tensor) }.
	ended := session runAsync: rows.
	ended awaitEnd.
	ended state = #completed ifFalse: [ self error: 'A run did not complete' ].
	running := self started: (product evaluateAsync: self endlessProduct).
	self prepareBinding.
	unfinished := {
		              cancelled.
		              running.
		              (session runAsync: rows).
		              binding evaluateAsync.
		              (self started: (ORTSession onBytesAsync: ORTTestModels slowToOpen)).
		              (ORTSession onBytesAsync: ORTTestModels slowToOpen) }
]

{ #category : 'private' }
ORTRestartCheck class >> started: aTask [
	"The same task, once ONNX Runtime works on it."

	[ aTask hasStarted ] whileFalse: [ 1 milliSecond wait ].
	^ aTask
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
	self verifyBinding.
	self verifyNested.
	self verifyWork.
	self refusedUse: [ product evaluateAsync: self endlessProduct ].
	ended wait do: [ :each | self refusedUse: [ each asPharoValue ] ].
	ended discard.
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
	tensor := session := file := nested := product := ended := unfinished := nil.
	3 timesRepeat: [ Smalltalk garbageCollect ].
	^ 'The restart check passed'
]

{ #category : 'private' }
ORTRestartCheck class >> verifyBinding [

	self refusedUse: [ binding evaluate ].
	self refusedUse: [ buffer refill: #( 1 2 ) ].
	self refusedUse: [ sparse values ].
	binding := buffer := sparse := nil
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

{ #category : 'private' }
ORTRestartCheck class >> verifyWork [
	"The runs and the openings of before were cancelled, and say so at once. A new run answers what Python answers."

	unfinished do: [ :each |
			[
				each waitAtMost: 1 second.
				self error: 'Work went on over the save' ]
				on: ORTRunCancelledError
				do: [ :error | error return ] ].
	unfinished allButFirstDo: [ :each |
			[ each wait ]
				on: ORTRunCancelledError
				do: [ :error |
						(error messageText includesSubstring: 'the image was saved or quit') ifFalse: [
							self error: 'It does not say why: ' , error messageText ] ] ].
	ORTRunQueue busyQueues ifNotEmpty: [ self error: 'A queue from before still has work' ].
	ORTSession onBytes: ORTTestModels squares do: [ :squares |
			((squares evaluateAsync: { ('X' -> #( #( 1 2 ) #( 3 4 ) #( 5 6 ) )) }) waitAtMost: 1 minute)
			= { ('Y' -> #( #( 1.0 4.0 ) #( 9.0 16.0 ) #( 25.0 36.0 ) )) } asOrderedDictionary ifFalse: [
				self error: 'A new run answered something else' ] ]
]
