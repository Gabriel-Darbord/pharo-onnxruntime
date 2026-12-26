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
- hasReturned: whether what the function answered was taken over
- values: the native values that it answered, from the name of each output, or nil
- answer: the same, or the Pharo objects made of them, until the end
- failure: the error that ended the work, or nil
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
		'cancelReason',
		'state',
		'outcome',
		'waiters',
		'values',
		'answer',
		'failure',
		'hasReturned'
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
	^ [
		  (self isFinishedOrSignals: semaphore) or: [
				  aDuration ifNil: [ semaphore wait ] ifNotNil: [ semaphore waitTimeoutMilliseconds: aDuration asMilliSeconds ].
				  self isFinished ] ] ensure: [ queue critical: [ waiters remove: semaphore ifAbsent: [ ] ] ]
]

{ #category : 'cancelling' }
ORTRun >> cancel [
	"Give up the run. Answer true when nobody will get a result: then waiting for me signals an ORTRunCancelledError. Answer false when I had completed or failed already.
	This does not wait. When ONNX Runtime works, it gives up after the operator that it computes now, and I end then."

	^ self cancelBecause: ''
]

{ #category : 'cancelling' }
ORTRun >> cancelBecause: aString [
	"Mark the cancellation immediately. Only a queued run can end here. Its inputs must be free before I wake the waiters."

	^ queue runtime complete: [
			  (queue critical: [
					   (self isFinished or: [ self isCancelAsked ]) ifFalse: [
							   cancelReason := aString.
							   self interrupt ].
					   state = #queued ]) ifTrue: [ self cancelIfQueued ].
			  self isCancelAsked ]
]

{ #category : 'private - cancelling' }
ORTRun >> cancelIfQueued [
	"Take the runtime lock before the queue lock. If the dispatcher took me in the meantime, it will see the cancellation and finish me itself."

	queue runtime critical: [
			queue critical: [
					(queue remove: self) ifTrue: [
							self letGo.
							self endCancelledWith: nil ] ] ]
]

{ #category : 'private - ending' }
ORTRun >> closeValuesOf: aDictionary [
	"Nil when the function answered nothing."

	aDictionary ifNotNil: [ aDictionary do: [ :each | each closeIfOpen ] ]
]

{ #category : 'private - running' }
ORTRun >> convert [
	"Make Pharo objects of what the function answered, when they are asked for. The native values stay until #finish."

	(values isNil or: [ self isCancelAsked ]) ifTrue: [ ^ self ].
	answersNativeValues ifTrue: [ ^ answer := values ].
	answer := [ frame convert: values ]
		          on: Error
		          do: [ :error |
				          failure := error.
				          nil ]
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
			self isFinished ifFalse: [
					outcome := anObject.
					state := aSymbol.
					frame := values := answer := failure := nil.
					waiters do: [ :each | each signal ] ] ]
]

{ #category : 'private - ending' }
ORTRun >> endCancelledWith: anError [

	self endAs: #cancelled with: (ORTRunCancelledError new
			 hasStarted: self hasStarted runtimeError: anError reason: cancelReason;
			 yourself)
]

{ #category : 'private - ending' }
ORTRun >> endUnlessCancelledSharing: retained [
	"Only a successful native result can expose an alias."

	^ queue critical: [
			  self isCancelAsked ifFalse: [
					  failure
						  ifNil: [
								  retained do: [ :each | each share ].
								  self endAs: #completed with: answer ]
						  ifNotNil: [ self endAs: #failed with: failure ] ].
			  self isFinished ]
]

{ #category : 'private - ending' }
ORTRun >> finish [
	"Keep the runtime lock from releasing the inputs until publication, so a writer cannot slip in. Close discarded values outside the queue lock."

	queue runtime complete: [
			queue runtime critical: [
					| retained |
					retained := answersNativeValues
						            ifTrue: [ handles asArray ]
						            ifFalse: [ #(  ) ].
					self letGo.
					answer == values ifFalse: [ self closeValuesOf: values ].
					(self endUnlessCancelledSharing: retained) ifFalse: [
							self closeValuesOf: values.
							self endCancelledWith: failure ] ] ]
]

{ #category : 'initialization' }
ORTRun >> frame: anORTRunFrame answersNativeValues: aBoolean [

	frame := anORTRunFrame.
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
	handles := OrderedCollection new.
	hasReturned := false.
	waiters := OrderedCollection new
]

{ #category : 'private - cancelling' }
ORTRun >> interrupt [
	"Mark my run options, which ONNX Runtime reads between two operators. This is the only call that is made while another thread works with the same object, and it only writes that mark. The caller holds the mutex of my queue, so the options are not released meanwhile. The mutex of the runtime is not needed."

	(self hasStarted and: [ options isNotNil and: [ queue runtime isValid ] ]) ifTrue: [
		queue runtime table call: 'RunOptionsSetTerminate' with: { options } ]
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

{ #category : 'private - waiting' }
ORTRun >> isFinishedOrSignals: aSemaphore [
	"Answer whether I ended. When I did not, I signal the semaphore at my end."

	^ queue critical: [
			  self isFinished ifFalse: [
					  waiters add: aSemaphore.
					  queue ensureDispatcher ].
			  self isFinished ]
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
	(released isNotNil and: [ queue runtime isValid ]) ifTrue: [ queue runtime call: 'ReleaseRunOptions' with: { released } ].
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
	"What the process of my queue does. When it is terminated, its successor sends this again. Each step goes to its end once it began, and is not done twice. Only #convert takes long: it can be cut, and then begins again."

	self isFinished ifTrue: [ ^ self ].
	self start.
	self hasStarted ifTrue: [
			call wait.
			self take.
			self convert ].
	self finish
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

	(self hasStarted or: [ failure isNotNil or: [ self isCancelAsked ] ]) ifTrue: [ ^ self ].
	self step: [
			options ifNil: [ options := queue runtime addressFrom: [ :out | queue runtime call: 'CreateRunOptions' with: { out } ] ].
			queue critical: [
					self isCancelAsked ifFalse: [
							call := queue runtime table pendingCall: frame functionName with: (frame argumentsWithOptions: options) in: queue worker.
							call start.
							state := #running ] ] ]
]

{ #category : 'accessing' }
ORTRun >> state [
	"#queued, #running, or the way I ended: #completed, #failed or #cancelled. After #cancel, I stay #running until ONNX Runtime returned."

	^ state
]

{ #category : 'private - running' }
ORTRun >> step: aBlock [
	"Evaluate the block to its end, and keep its error."

	queue runtime complete: [
			aBlock
				on: Error
				do: [ :error | failure := error ] ]
]

{ #category : 'initialization' }
ORTRun >> submitHolding: aCollection [
	"Hold these handles and go into the queue. Answer nil, or why the queue refuses me: then I let go of everything. The caller holds the mutex of the runtime, and can be terminated at any time: I hold the handles as long as I am in the queue."

	^ queue runtime complete: [
			  | refusal |
			  aCollection do: [ :each |
					  each hold.
					  handles add: each ].
			  refusal := queue add: self.
			  refusal ifNotNil: [ self letGo ].
			  refusal ]
]

{ #category : 'private - running' }
ORTRun >> take [
	"Own what the function answered, once it returned, or keep its error. What nobody gets is released."

	hasReturned ifTrue: [ ^ self ].
	self step: [
			hasReturned := true.
			queue runtime critical: [ queue runtime table finish: call ].
			self isCancelAsked
				ifTrue: [ frame releaseOutputs ]
				ifFalse: [ values := frame takeOutputs ] ]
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
