"
I am one run of a model that goes on while the image works. The session makes me:

	run := session evaluateAsync: { 'x' -> #( 1 2 ) }.
	run wait

Any process can wait for me, as often as it wants. Each one gets the same dictionary, or an error of its own with the same content. A process that gives up after a time, or that is terminated, changes nothing for me and for the others:

	run waitAtMost: 2 seconds ifTimedOut: [ run cancel ]

I end once, in one of three ways: #completed, #failed or #cancelled. A cancel that comes before the end wins, even when ONNX Runtime has the results already. Then nobody gets them, and waiting signals an ORTRunCancelledError.

ONNX Runtime looks at a cancel between two operators, and never inside one. I end when its function returned, not before: until then it reads the inputs. So I keep the native inputs and the session, and you can close or forget them at once. You can forget me too: I go on, and the garbage collector releases what I answered.

With #runAsync:, the values that I answer belong to whoever waited. They close them once, however many they are. #discard gives up the run and what it answered.

Instance variables, beside those of every ORTTask:
- frame: the ORTRunFrame that the function uses, or nil at the end
- handles: the ORTHandles of the session and the inputs, which I hold
- answersNativeValues: whether I answer ORTValues, and not Pharo objects
- values: the native values that it answered, from the name of each output, or nil. #answer is the same, or the Pharo objects made of them
"
Class {
	#name : 'ORTRun',
	#superclass : 'ORTTask',
	#instVars : [
		'frame',
		'handles',
		'answersNativeValues',
		'values'
	],
	#category : 'ONNXRuntime-Sessions',
	#package : 'ONNXRuntime',
	#tag : 'Sessions'
}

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

{ #category : 'private - running' }
ORTRun >> createOptions [

	^ queue runtime addressFrom: [ :out | queue runtime call: 'CreateRunOptions' with: { out } ]
]

{ #category : 'accessing' }
ORTRun >> description [

	^ 'run'
]

{ #category : 'cancelling' }
ORTRun >> discard [
	"Give up the run and what it answered: cancel it, or close the native values when they are there already. Nobody can use them after that."

	self cancel ifTrue: [ ^ self ].
	(answersNativeValues and: [ state = #completed ]) ifTrue: [ self closeValuesOf: outcome ]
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

{ #category : 'private - ending' }
ORTRun >> forgetWork [

	frame := values := nil
]

{ #category : 'initialization' }
ORTRun >> frame: anORTRunFrame answersNativeValues: aBoolean [

	frame := anORTRunFrame.
	answersNativeValues := aBoolean.
	queue := frame runtime runQueue
]

{ #category : 'initialization' }
ORTRun >> initialize [

	super initialize.
	handles := OrderedCollection new
]

{ #category : 'private - ending' }
ORTRun >> letGo [
	"No native code uses the session or the inputs any more."

	super letGo.
	[ handles isEmpty ] whileFalse: [ handles removeFirst letGo ]
]

{ #category : 'private - cancelling' }
ORTRun >> markOptions [

	queue runtime table call: 'RunOptionsSetTerminate' with: { options }
]

{ #category : 'private - running' }
ORTRun >> newCall [

	^ queue runtime table pendingCall: frame functionName with: (frame argumentsWithOptions: options) in: queue worker
]

{ #category : 'private - ending' }
ORTRun >> optionsReleaser [

	^ 'ReleaseRunOptions'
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
ORTRun >> takeResult [
	"What nobody gets is released."

	self isCancelAsked
		ifTrue: [ frame releaseOutputs ]
		ifFalse: [ values := frame takeOutputs ]
]
