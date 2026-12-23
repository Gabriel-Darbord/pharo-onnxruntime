"
I am one run of a model that goes on while the image works. The session makes me:

	run := session evaluateAsync: { 'x' -> #( 1 2 ) }.
	run wait

Any process can wait for me, as often as it wants. Each one gets the same dictionary, or an error of its own with the same content. A process that gives up after a time, or that is terminated, changes nothing for me and for the others:

	run waitAtMost: 2 seconds ifTimedOut: [ run cancel ]

I end once, in one of three ways: #completed, #failed or #cancelled. A cancel that comes before the end wins, even when ONNX Runtime has the results already. Then nobody gets them, and waiting signals an ORTRunCancelledError.

ONNX Runtime looks at a cancel between two operators, and never inside one. I end when its function returned, not before: until then it reads the inputs. So I keep the native inputs and the session, and you can close or forget them at once. You can forget me too: I go on, and the garbage collector releases what I answered.

With #runAsync:, the values that I answer belong to whoever waited. They close them once, however many they are. #discard gives up the run and what it answered.

Instance variables:
- queue: the ORTRunQueue where I wait for my turn. Its mutex guards my state
- frame: the ORTRunFrame that the function uses, or nil at the end
- handles: the ORTHandles of the session and the inputs, which I hold
- answersNativeValues: whether I answer ORTValues, and not Pharo objects
- options: the address of my own run options, which a cancel marks, or nil
- call: the ORTPendingCall, or nil before it starts
- isCollecting: whether a process began to read what the function answered
- cancelReason: a string once somebody cancelled me, empty when there is nothing to add to it
- state: #queued, #running, #completed, #failed or #cancelled
- outcome: at the end, a dictionary or an error
- waiters: the semaphores of the processes that wait
"
Class {
	#name : 'ORTRun',
	#superclass : 'Object',
	#instVars : [
		'queue',
		'frame',
		'handles',
		'answersNativeValues',
		'options',
		'call',
		'isCollecting',
		'cancelReason',
		'state',
		'outcome',
		'waiters'
	],
	#category : 'ONNXRuntime-Sessions',
	#package : 'ONNXRuntime',
	#tag : 'Sessions'
}

{ #category : 'private - ending' }
ORTRun >> abandon [
	"The image was started again without a shutdown: the thread that worked for me is gone, and its addresses mean nothing."

	cancelReason := 'the image was started again'.
	options := nil.
	self endCancelledWith: nil
]

{ #category : 'waiting' }
ORTRun >> awaitEnd [
	"Wait until I end, whatever the way."

	self awaitEndFor: nil
]

{ #category : 'private - waiting' }
ORTRun >> awaitEndFor: aDuration [
	"Answer whether I ended in time. Without a duration, wait until then. Each process has a semaphore of its own, so that one which is terminated or gives up takes nothing from the others."

	| semaphore |
	semaphore := Semaphore new.
	queue critical: [
			self isFinished ifTrue: [ ^ true ].
			waiters add: semaphore.
			queue ensureDispatcher ].
	^ [
		  aDuration ifNil: [ semaphore wait ] ifNotNil: [ semaphore waitTimeoutMilliseconds: aDuration asMilliSeconds ].
		  self isFinished ] ensure: [ queue critical: [ waiters remove: semaphore ifAbsent: [ ] ] ]
]

{ #category : 'cancelling' }
ORTRun >> cancel [
	"Give up the run. Answer true when nobody will get a result: then waiting for me signals an ORTRunCancelledError. Answer false when I had completed or failed already.
	This does not wait. When ONNX Runtime works, it gives up after the operator that it computes now, and I end then."

	^ self cancelBecause: ''
]

{ #category : 'cancelling' }
ORTRun >> cancelBecause: aString [

	| hasLeft |
	hasLeft := false.
	[
		queue critical: [
				self isFinished ifTrue: [ ^ state = #cancelled ].
				self isCancelAsked ifFalse: [
						cancelReason := aString.
						self interrupt ].
				hasLeft := queue remove: self ] ] ensure: [
			hasLeft ifTrue: [
					self letGo.
					self endCancelledWith: nil ] ].
	^ true
]

{ #category : 'private - ending' }
ORTRun >> closeValuesOf: aDictionary [

	aDictionary do: [ :each | each closeIfOpen ]
]

{ #category : 'private - running' }
ORTRun >> collect [
	"What the function answered, once it returned. Signal its error when there is one. What nobody gets is released."

	isCollecting ifTrue: [ ORTError signal: 'The process that read the results was terminated.' ].
	isCollecting := true.
	^ [
		  frame runtime critical: [ frame runtime table finish: call ].
		  self isCancelAsked
			  ifTrue: [
					  frame releaseOutputs.
					  nil ]
			  ifFalse: [
					  answersNativeValues
						  ifTrue: [ frame takeOutputs ]
						  ifFalse: [ ORTRunFrame pharoValuesOf: frame takeOutputs ] ] ] ifCurtailed: [ frame releaseOutputs ]
]

{ #category : 'cancelling' }
ORTRun >> discard [
	"Give up the run and what it answered: cancel it, or close the native values when they are there already. Nobody can use them after that."

	self cancel ifTrue: [ ^ self ].
	(answersNativeValues and: [ state = #completed ]) ifTrue: [ self closeValuesOf: outcome ]
]

{ #category : 'private - ending' }
ORTRun >> endAs: aSymbol with: anObject [

	queue critical: [
			self isFinished ifTrue: [ ^ self ].
			outcome := anObject.
			state := aSymbol.
			frame := nil.
			waiters do: [ :each | each signal ] ]
]

{ #category : 'private - ending' }
ORTRun >> endCancelledWith: anError [

	self endAs: #cancelled with: (ORTRunCancelledError new
			 hasStarted: self hasStarted runtimeError: anError reason: cancelReason;
			 yourself)
]

{ #category : 'private - ending' }
ORTRun >> endWith: aDictionary failure: anError [
	"The race with #cancel is decided here, once. The values that nobody gets are closed before I end, and without the mutex of my queue."

	queue critical: [
			self isCancelAsked ifFalse: [
				^ anError ifNil: [ self endAs: #completed with: aDictionary ] ifNotNil: [ self endAs: #failed with: anError ] ] ].
	(answersNativeValues and: [ aDictionary isNotNil ]) ifTrue: [ self closeValuesOf: aDictionary ].
	self endCancelledWith: anError
]

{ #category : 'initialization' }
ORTRun >> frame: anORTRunFrame handles: aCollection answersNativeValues: aBoolean [

	frame := anORTRunFrame.
	handles := aCollection asOrderedCollection.
	answersNativeValues := aBoolean.
	queue := frame runtime runQueue
]

{ #category : 'testing' }
ORTRun >> hasStarted [
	"Whether ONNX Runtime got the work."

	^ call isNotNil and: [ call hasStarted ]
]

{ #category : 'initialization' }
ORTRun >> initialize [

	super initialize.
	state := #queued.
	isCollecting := false.
	waiters := OrderedCollection new
]

{ #category : 'private - cancelling' }
ORTRun >> interrupt [
	"Mark my run options, which ONNX Runtime reads between two operators. This is the only call that is made while another thread works with the same object, and it only writes that mark. The caller holds the mutex of my queue, so the options are not released meanwhile. The mutex of the runtime is not needed: another process could hold it for a long time."

	(self hasStarted and: [ options isNotNil and: [ frame runtime isValid ] ]) ifTrue: [
		frame runtime table call: 'RunOptionsSetTerminate' with: { options } ]
]

{ #category : 'testing' }
ORTRun >> isCancelAsked [

	^ cancelReason isNotNil
]

{ #category : 'testing' }
ORTRun >> isFinished [
	"Whether waiting for me answers at once."

	^ #( #completed #failed #cancelled ) includes: state
]

{ #category : 'private - ending' }
ORTRun >> letGo [
	"No native code uses my options, the session or the inputs any more."

	| released |
	released := queue critical: [
			            | address |
			            address := options.
			            options := nil.
			            address ].
	(released isNotNil and: [ frame runtime isValid ]) ifTrue: [ frame runtime call: 'ReleaseRunOptions' with: { released } ].
	[ handles isEmpty ] whileFalse: [ handles removeFirst letGo ]
]

{ #category : 'private - waiting' }
ORTRun >> outcome [
	"An error is signaled in the process that asks. Each one gets a copy, because an error remembers where it was signaled."

	^ state = #completed
		  ifTrue: [ outcome ]
		  ifFalse: [ outcome copy signal ]
]

{ #category : 'private - running' }
ORTRun >> perform [
	"What the process of my queue does. When it is terminated, its successor sends this again. It then waits for the call that goes on, and starts nothing twice."

	| values failure |
	self isFinished ifTrue: [ ^ self ].
	[
		self start.
		self hasStarted ifTrue: [
				call wait.
				values := self collect ] ]
		on: Error
		do: [ :error | failure := error ].
	self letGo.
	self endWith: values failure: failure
]

{ #category : 'printing' }
ORTRun >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: state;
		nextPut: $)
]

{ #category : 'private - running' }
ORTRun >> start [
	"Begin the native work, unless somebody cancelled me before."

	self hasStarted ifTrue: [ ^ self ].
	options ifNil: [ options := frame runtime addressFrom: [ :out | frame runtime call: 'CreateRunOptions' with: { out } ] ].
	queue critical: [
			self isCancelAsked ifFalse: [
					call := frame runtime table pendingCall: 'Run' with: (frame argumentsWithOptions: options) in: queue worker.
					call start.
					state := #running ] ]
]

{ #category : 'accessing' }
ORTRun >> state [
	"#queued, #running, or the way I ended: #completed, #failed or #cancelled. After #cancel, I stay #running until ONNX Runtime returned."

	^ state
]

{ #category : 'initialization' }
ORTRun >> submit [
	"Go into the queue. When it refuses me, I let go of everything."

	[ queue add: self ] ifCurtailed: [ self letGo ]
]

{ #category : 'waiting' }
ORTRun >> wait [
	"Wait until I end, and answer the dictionary from the name of each output to its value. When I failed or was cancelled, signal the error. The process of the user interface should not wait: fork another one."

	self awaitEndFor: nil.
	^ self outcome
]

{ #category : 'waiting' }
ORTRun >> waitAtMost: aDuration [
	"The same, but signal an ORTRunTimeoutError when it takes longer. I go on then."

	^ self waitAtMost: aDuration ifTimedOut: [
			  ORTRunTimeoutError signal:
				  ('The run did not end after {1}. It goes on until it ends or is cancelled.' format: { aDuration humanReadablePrintString }) ]
]

{ #category : 'waiting' }
ORTRun >> waitAtMost: aDuration ifTimedOut: aBlock [
	"The same, but answer the value of the block when it takes longer. I go on then."

	^ (self awaitEndFor: aDuration)
		  ifTrue: [ self outcome ]
		  ifFalse: aBlock
]
