"
I bind native inputs and selected outputs to one open session. I keep the native binding between calls. I accept one run at a time. #evaluate copies each answer, so that another run cannot change it.

Example:

	session binding closeAfter: [ :io |
		io bindInput: 'X' to: x; bindOutput: 'Y' to: y; evaluate ]
"
Class {
	#name : 'ORTBinding',
	#superclass : 'Object',
	#instVars : [
		'session',
		'handle',
		'inputs',
		'outputs',
		'busy',
		'dirty'
	],
	#category : 'ONNXRuntime-Sessions',
	#package : 'ONNXRuntime',
	#tag : 'Sessions'
}

{ #category : 'binding' }
ORTBinding >> bindInput: name to: value [

	self change: [
			(inputs includesKey: name) ifTrue: [ self duplicate: name ].
			self setInput: name to: value ]
]

{ #category : 'binding' }
ORTBinding >> bindOutput: name [

	self bindOutput: name to: nil
]

{ #category : 'binding' }
ORTBinding >> bindOutput: name to: tensor [

	self change: [
			(outputs includesKey: name) ifTrue: [ self duplicate: name ].
			self setOutput: name to: tensor ]
]

{ #category : 'private' }
ORTBinding >> change: aBlock [

	handle runtime complete: [
			handle runtime critical: [
					self checkIdle.
					aBlock value.
					dirty := true.
					handle runtime call: 'ClearBoundInputs' with: { handle address }.
					handle runtime call: 'ClearBoundOutputs' with: { handle address } ] ]
]

{ #category : 'private' }
ORTBinding >> checkIdle [

	handle address.
	handle sessionAddress.
	busy ifTrue: [ ORTInvalidValueError signal: 'The binding already has a live run' ]
]

{ #category : 'binding' }
ORTBinding >> clearInputs [

	self change: [ inputs removeAll ]
]

{ #category : 'binding' }
ORTBinding >> clearOutputs [

	self change: [ outputs removeAll ]
]

{ #category : 'closing' }
ORTBinding >> close [

	handle runtime complete: [
			handle runtime critical: [
					handle release.
					inputs removeAll.
					outputs removeAll ] ]
]

{ #category : 'closing' }
ORTBinding >> closeAfter: aBlock [

	^ [ aBlock value: self ] ensure: [ handle runtime critical: [ handle isOpen ifTrue: [ self close ] ] ]
]

{ #category : 'private' }
ORTBinding >> duplicate: name [

	ORTInvalidValueError signal: 'Already bound, use rebind for ' , name
]

{ #category : 'running' }
ORTBinding >> evaluate [

	| frame values result success runtime |
	runtime := handle runtime.
	success := false.
	^ [
		  runtime complete: [
				  runtime critical: [
						  frame := self prepare.
						  runtime call: frame functionName with: (frame argumentsWithOptions: nil).
						  values := frame takeOutputs ] ].
		  result := frame convert: values.
		  success := true.
		  result ] ensure: [
			  values ifNotNil: [ values do: [ :each | each closeIfOpen ] ].
			  frame ifNotNil: [ runtime complete: [ runtime critical: [ frame finishWithSuccess: success ] ] ] ]
]

{ #category : 'running' }
ORTBinding >> evaluateAsync [

	| runtime run refusal |
	runtime := handle runtime.
	run := ORTBoundRun new.
	refusal := runtime complete: [
			           runtime critical: [
					           | frame reason |
					           frame := self prepare.
					           reason := [
						                     run frame: frame answersNativeValues: false.
						                     run submitHolding: #(  ) ] ifCurtailed: [ frame finishWithSuccess: false ].
					           reason ifNotNil: [ frame finishWithSuccess: false ].
					           reason ] ].
	refusal ifNotNil: [ ORTRunRefusedError signal: refusal ].
	^ run
]

{ #category : 'private' }
ORTBinding >> finished: success [

	success ifFalse: [ dirty := true ].
	busy := false
]

{ #category : 'closing' }
ORTBinding >> isClosed [

	^ handle isOpen not or: [ handle isSessionOpen not ]
]

{ #category : 'private' }
ORTBinding >> outputNamed: name [

	^ session outputNamed: name
]

{ #category : 'private' }
ORTBinding >> prepare [

	| frame |
	self checkIdle.
	frame := ORTBoundFrame new
		         runtime: handle runtime session: handle sessionAddress;
		         yourself.
	busy := true.
	^ [
		  frame reserve: handle owner: self.
		  frame reserveOutputs: outputs.
		  session checkOutputs: outputs keys.
		  session checkInputs: inputs keys.
		  frame reserveInputs: inputs.
		  dirty ifTrue: [
				  frame bindInputs: inputs outputs: outputs.
				  dirty := (outputs includes: nil) or: [ frame hasDirectOutputs ] ].
		  frame ] ifCurtailed: [ frame finishWithSuccess: false ]
]

{ #category : 'binding' }
ORTBinding >> rebindInput: name to: value [

	self change: [
			(inputs includesKey: name) ifFalse: [ ORTInvalidValueError signal: 'Input is not bound' ].
			self setInput: name to: value ]
]

{ #category : 'binding' }
ORTBinding >> rebindOutput: name to: tensor [

	self change: [
			(outputs includesKey: name) ifFalse: [ ORTInvalidValueError signal: 'Output is not bound' ].
			self setOutput: name to: tensor ]
]

{ #category : 'initialization' }
ORTBinding >> session: aSession handle: aHandle [

	session := aSession.
	inputs := OrderedDictionary new.
	outputs := OrderedDictionary new.
	dirty := true.
	busy := false.
	handle := ORTBindingHandle new.
	handle createFor: self session: aHandle
]

{ #category : 'private' }
ORTBinding >> setInput: name to: value [

	| checked |
	checked := session valueFrom: value for: name.
	checked isAbsent ifFalse: [
			(session inputNamed: name) valueType checkType: checked valueType.
			checked handleFor: handle runtime.
			(outputs includes: checked) ifTrue: [ ORTInvalidValueError signal: 'An output cannot also be an input' ] ].
	inputs at: name copy put: checked
]

{ #category : 'private' }
ORTBinding >> setOutput: name to: tensor [

	| info |
	info := session outputNamed: name.
	info valueType checkSupported.
	tensor ifNotNil: [
			(info isTensor and: [ tensor isKindOf: ORTTensor ]) ifFalse: [
				ORTInvalidValueError signal: 'Preallocation needs a dense tensor' ].
			info valueType checkType: tensor valueType.
			(tensor storageFor: handle runtime) checkWritable.
			(inputs includes: tensor) ifTrue: [ ORTInvalidValueError signal: 'An input cannot also be an output' ].
			outputs keysAndValuesDo: [ :other :target |
				(other ~= name and: [ target == tensor ]) ifTrue: [ ORTInvalidValueError signal: 'Two outputs cannot share a buffer' ] ] ].
	outputs at: name copy put: tensor
]
