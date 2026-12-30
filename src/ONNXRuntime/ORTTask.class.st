"
I am work of ONNX Runtime that goes on while the image works. My subclasses are the run of a model, ORTRun, and the opening of one, ORTOpening. An ORTRunQueue gives me to a native thread.

Any process can wait for me, as often as it wants. Each one gets the same answer, or an error of its own with the same content. A process that gives up after a time, or that is terminated, changes nothing for me and for the others.

	run := session evaluateAsync: { 'x' -> #( 1 2 ) }.
	run waitAtMost: 2 seconds ifTimedOut: [ run cancel ]

I end once, in one of three ways: #completed, #failed or #cancelled. A cancel that comes before the end wins, even when ONNX Runtime has done the work already. Then nobody gets what it made, and waiting signals an ORTRunCancelledError. I end when the native function returned, not before: until then it uses its arguments.

A subclass says which function to call, and with what:

- #createOptions makes the native options, which a cancel marks
- #newCall answers the ORTPendingCall
- #markOptions tells ONNX Runtime to give up
- #optionsReleaser names the function that releases the options
- #takeResult owns what the function made
- #convert makes the answer of it
- #finish lets go of everything and ends
- #description names the work in the messages of errors
- #discard gives up the work and what it made

Instance variables:
- queue: the ORTRunQueue where I wait for my turn. Its mutex guards my state
- options: the address of my own native options, or nil
- call: the ORTPendingCall, or nil before it starts
- hasReturned: whether what the function answered was taken over
- answer: what those who wait will get, until the end
- failure: the error that ended the work, or nil
- cancelReason: a string once somebody cancelled me, empty when there is nothing to add to it
- state: #queued, #running, #completed, #failed or #cancelled
- outcome: at the end, the answer or an error
- waiters: the semaphores of the processes that wait
"
Class {
	#name : 'ORTTask',
	#superclass : 'Object',
	#instVars : [
		'queue',
		'options',
		'call',
		'cancelReason',
		'state',
		'outcome',
		'waiters',
		'answer',
		'failure',
		'hasReturned'
	],
	#category : 'ONNXRuntime-Sessions',
	#package : 'ONNXRuntime',
	#tag : 'Sessions'
}

{ #category : 'private - ending' }
ORTTask >> abandon [
	"The image was started again without a shutdown: the thread that worked for me is gone, and its addresses mean nothing."

	cancelReason := 'the image was started again'.
	options := nil.
	self endCancelledWith: nil
]

{ #category : 'waiting' }
ORTTask >> awaitEnd [
	"Wait until I end, whatever the way."

	self awaitEndFor: nil
]

{ #category : 'private - waiting' }
ORTTask >> awaitEndFor: aDuration [
	"Answer whether I ended in time. Without a duration, wait until then. Each process has a semaphore of its own, so that one which is terminated or gives up takes nothing from the others."

	| semaphore |
	semaphore := Semaphore new.
	^ [
		  (self isFinishedOrSignals: semaphore) or: [
				  aDuration ifNil: [ semaphore wait ] ifNotNil: [ semaphore waitTimeoutMilliseconds: aDuration asMilliSeconds ].
				  self isFinished ] ] ensure: [ queue critical: [ waiters remove: semaphore ifAbsent: [ ] ] ]
]

{ #category : 'cancelling' }
ORTTask >> cancel [
	"Give up the work. Answer true when nobody will get a result: then waiting for me signals an ORTRunCancelledError. Answer false when I had completed or failed already.
	This does not wait. When ONNX Runtime works, it gives up when it looks at the cancel the next time, and I end then."

	^ self cancelBecause: ''
]

{ #category : 'cancelling' }
ORTTask >> cancelBecause: aString [
	"Mark the cancellation immediately. Only a task in the queue can end here. Its arguments must be free before I wake the waiters."

	^ queue runtime complete: [
			  (queue critical: [
					   (self isFinished or: [ self isCancelAsked ]) ifFalse: [
							   cancelReason := aString.
							   self interrupt ].
					   state = #queued ]) ifTrue: [ self cancelIfQueued ].
			  self isCancelAsked ]
]

{ #category : 'private - cancelling' }
ORTTask >> cancelIfQueued [
	"Take the runtime lock before the queue lock. If the dispatcher took me in the meantime, it will see the cancellation and finish me itself."

	queue runtime critical: [
			queue critical: [
					(queue remove: self) ifTrue: [
							self letGo.
							self endCancelledWith: nil ] ] ]
]

{ #category : 'private - running' }
ORTTask >> convert [
	"Make the answer of what the function gave. This can take long, and can be cut and begin again."

	self subclassResponsibility
]

{ #category : 'private - running' }
ORTTask >> createOptions [
	"The address of the native options of this one call."

	^ self subclassResponsibility
]

{ #category : 'accessing' }
ORTTask >> description [
	"What I am, for the messages of my errors."

	^ self subclassResponsibility
]

{ #category : 'cancelling' }
ORTTask >> discard [
	"Give up the work, and release what it made."

	self subclassResponsibility
]

{ #category : 'private - ending' }
ORTTask >> endAs: aSymbol with: anObject [

	queue critical: [
			self isFinished ifFalse: [
					outcome := anObject.
					state := aSymbol.
					answer := failure := nil.
					self forgetWork.
					waiters do: [ :each | each signal ] ] ]
]

{ #category : 'private - ending' }
ORTTask >> endCancelledWith: anError [

	self endAs: #cancelled with: (ORTRunCancelledError new
			 description: self description
			 hasStarted: self hasStarted
			 runtimeError: anError
			 reason: cancelReason;
			 yourself)
]

{ #category : 'private - ending' }
ORTTask >> finish [
	"Let go of everything that the function used, and then end."

	self subclassResponsibility
]

{ #category : 'private - ending' }
ORTTask >> forgetWork [
	"I ended: whoever keeps me must not keep in memory what only the work needed."

	
]

{ #category : 'testing' }
ORTTask >> hasStarted [
	"Whether ONNX Runtime got the work."

	^ call isNotNil and: [ call hasStarted ]
]

{ #category : 'initialization' }
ORTTask >> initialize [

	super initialize.
	state := #queued.
	hasReturned := false.
	waiters := OrderedCollection new
]

{ #category : 'private - cancelling' }
ORTTask >> interrupt [
	"Mark my native options, at which ONNX Runtime looks while it works. This is the only call that is made while another thread works with the same object, and it only writes that mark. The caller holds the mutex of my queue, so the options are not released meanwhile. The mutex of the runtime is not needed."

	(self hasStarted and: [ options isNotNil and: [ queue runtime isValid ] ]) ifTrue: [ self markOptions ]
]

{ #category : 'testing' }
ORTTask >> isCancelAsked [

	^ cancelReason isNotNil
]

{ #category : 'testing' }
ORTTask >> isFinished [
	"Whether waiting for me answers at once."

	^ #( #completed #failed #cancelled ) includes: state
]

{ #category : 'private - waiting' }
ORTTask >> isFinishedOrSignals: aSemaphore [
	"Answer whether I ended. When I did not, I signal the semaphore at my end."

	^ queue critical: [
			  self isFinished ifFalse: [
					  waiters add: aSemaphore.
					  queue ensureDispatcher ].
			  self isFinished ]
]

{ #category : 'private - ending' }
ORTTask >> letGo [
	"No native code uses my options or my arguments any more."

	| released |
	released := queue critical: [
			            | address |
			            address := options.
			            options := nil.
			            address ].
	(released isNotNil and: [ queue runtime isValid ]) ifTrue: [ queue runtime call: self optionsReleaser with: { released } ]
]

{ #category : 'private - cancelling' }
ORTTask >> markOptions [
	"Tell ONNX Runtime to give up the work."

	self subclassResponsibility
]

{ #category : 'private - running' }
ORTTask >> newCall [
	"The call of the native function, ready to start."

	^ self subclassResponsibility
]

{ #category : 'private - ending' }
ORTTask >> optionsReleaser [

	^ self subclassResponsibility
]

{ #category : 'private - waiting' }
ORTTask >> outcome [
	"An error is signaled in the process that asks. Each one gets a copy, because an error remembers where it was signaled."

	^ state = #completed
		  ifTrue: [ outcome ]
		  ifFalse: [ outcome copy signal ]
]

{ #category : 'private - running' }
ORTTask >> perform [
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
ORTTask >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: state;
		nextPut: $)
]

{ #category : 'private - running' }
ORTTask >> start [
	"Begin the native work, unless somebody cancelled me before."

	(self hasStarted or: [ failure isNotNil or: [ self isCancelAsked ] ]) ifTrue: [ ^ self ].
	self step: [
			options ifNil: [ options := self createOptions ].
			queue critical: [
					self isCancelAsked ifFalse: [
							call := self newCall.
							call start.
							state := #running ] ] ]
]

{ #category : 'accessing' }
ORTTask >> state [
	"#queued, #running, or the way I ended: #completed, #failed or #cancelled. After #cancel, I stay #running until ONNX Runtime returned."

	^ state
]

{ #category : 'private - running' }
ORTTask >> step: aBlock [
	"Evaluate the block to its end, and keep its error."

	queue runtime complete: [
			aBlock
				on: Error
				do: [ :error | failure := error ] ]
]

{ #category : 'private - running' }
ORTTask >> take [
	"Own what the function made, once it returned, or keep its error."

	hasReturned ifTrue: [ ^ self ].
	self step: [
			hasReturned := true.
			queue runtime critical: [ queue runtime table finish: call ].
			self takeResult ]
]

{ #category : 'private - running' }
ORTTask >> takeResult [
	"The function did its work: own what it made."

	self subclassResponsibility
]

{ #category : 'waiting' }
ORTTask >> wait [
	"Wait until I end, and answer the result. When I failed or was cancelled, signal the error. The process of the user interface should not wait: fork another one."

	self awaitEndFor: nil.
	^ self outcome
]

{ #category : 'waiting' }
ORTTask >> waitAtMost: aDuration [
	"The same, but signal an ORTRunTimeoutError when it takes longer. I go on then."

	^ self waitAtMost: aDuration ifTimedOut: [
			  ORTRunTimeoutError signal: ('The {1} did not end after {2}. It goes on until it ends or is cancelled.' format: {
						   self description.
						   aDuration humanReadablePrintString }) ]
]

{ #category : 'waiting' }
ORTTask >> waitAtMost: aDuration ifTimedOut: aBlock [
	"The same, but answer the value of the block when it takes longer. I go on then."

	^ (self awaitEndFor: aDuration)
		  ifTrue: [ self outcome ]
		  ifFalse: aBlock
]
