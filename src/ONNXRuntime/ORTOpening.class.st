"
I am the opening of one model that goes on while the image works. The session class makes me:

	opening := ORTSession onFileAsync: 'model.onnx'.
	session := opening wait

Any process can wait for me, and each one gets the same session, or the error. #waitAtMost:ifTimedOut:, #cancel and the state are the ones of every ORTTask. The session belongs to those who wait: they close it once. When all of them forget it, the garbage collector releases the model. #discard gives up the opening, or closes the session that it gave.

ONNX Runtime looks at a cancel between the steps of the opening, such as two optimizations of the model, and never inside one. I end when its function returned.

The bytes of a model are not copied. Do not change them before I ended. I forget them then.

ORTSession class>>onFile: and the messages like it wait for me too. The process that sends them is the only one that can get the session, so it cancels me when it is terminated meanwhile.

Instance variables:
- session: the ORTSession, which is closed until I end well
- settings: a copy of the ORTSessionOptions, as they were when I was made
- functionName: the function of the C API that opens the model
- source: the arguments that say where the model is
- result: where the function writes the address of the native session
- handle: the ORTHandle of the native session, or nil when there is none
- answer: what the model says of its inputs and outputs
"
Class {
	#name : 'ORTOpening',
	#superclass : 'ORTTask',
	#instVars : [
		'session',
		'functionName',
		'source',
		'result',
		'handle',
		'settings'
	],
	#category : 'ONNXRuntime-Sessions',
	#package : 'ONNXRuntime',
	#tag : 'Sessions'
}

{ #category : 'private - running' }
ORTOpening >> convert [
	"Read what the model says of its inputs and outputs."

	(handle isNil or: [ self isCancelAsked ]) ifTrue: [ ^ self ].
	answer := [ session valueInfosAt: handle ]
		          on: Error
		          do: [ :error |
				          failure := error.
				          nil ]
]

{ #category : 'private - running' }
ORTOpening >> createOptions [

	^ settings createIn: queue runtime
]

{ #category : 'accessing' }
ORTOpening >> description [

	^ 'opening of the model'
]

{ #category : 'cancelling' }
ORTOpening >> discard [
	"Give up the opening: cancel it, or close the session when it is there already. Nobody can use it after that."

	self cancel ifTrue: [ ^ self ].
	state = #completed ifTrue: [ outcome closeIfOpen ]
]

{ #category : 'private - ending' }
ORTOpening >> endIfOpened [
	"Answer whether I ended well. A cancel wins until then."

	^ queue critical: [
			  (failure isNil and: [ self isCancelAsked not ]) ifTrue: [
					  session openedAt: handle with: answer.
					  self endAs: #completed with: session ].
			  self isFinished ]
]

{ #category : 'private - ending' }
ORTOpening >> endWithoutSession [

	queue critical: [
			self isCancelAsked
				ifTrue: [ self endCancelledWith: failure ]
				ifFalse: [ self endAs: #failed with: failure ] ]
]

{ #category : 'private - ending' }
ORTOpening >> finish [
	"A native session that nobody gets is released before I end."

	queue runtime complete: [
			queue runtime critical: [
					self letGo.
					self endIfOpened ifFalse: [
							handle ifNotNil: [ handle releaseIfOpen ].
							self endWithoutSession ] ] ]
]

{ #category : 'private - ending' }
ORTOpening >> forgetWork [
	"The bytes of the model can be large."

	source := nil
]

{ #category : 'private - cancelling' }
ORTOpening >> markOptions [

	queue runtime table call: 'SessionOptionsSetLoadCancellationFlag' with: {
			options.
			true }
]

{ #category : 'private - running' }
ORTOpening >> newCall [

	^ queue runtime table
		  pendingCall: functionName
		  with: { queue runtime environment } , source , {
				  options.
				  result }
		  in: queue worker
]

{ #category : 'private - ending' }
ORTOpening >> optionsReleaser [

	^ 'ReleaseSessionOptions'
]

{ #category : 'initialization' }
ORTOpening >> session: anORTSession function: aName source: arguments runtime: aRuntime [
	"The options are read when my turn comes. Somebody can change them before, so I have a copy."

	session := anORTSession.
	settings := anORTSession options copy.
	functionName := aName.
	source := arguments.
	queue := aRuntime openingQueue.
	result := ByteArray new: ExternalAddress wordSize
]

{ #category : 'initialization' }
ORTOpening >> submit [
	"The refusal is signaled without a mutex: a debugger could stay open on it."

	(queue add: self) ifNotNil: [ :refusal | ORTRunRefusedError signal: refusal ]
]

{ #category : 'private - running' }
ORTOpening >> takeResult [

	handle := queue runtime
		          own: [ result pointerAt: 1 ]
		          releasedBy: 'ReleaseSession'
		          named: 'session'
		          for: session
]

{ #category : 'waiting' }
ORTOpening >> waitOrDiscard [
	"The same as #wait, for the only process that can get the session: when it is terminated, nobody needs me any more."

	^ [ self wait ] ifCurtailed: [ self discard ]
]
