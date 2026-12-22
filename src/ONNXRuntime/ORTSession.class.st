"
I am a model, loaded and ready to run. I come from a file or from the bytes of one.

Example, with Pharo arrays:

	ORTSession onFile: 'model.onnx' do: [ :session |
		session evaluate: { 'x' -> #( #( 1 2 ) #( 3 4 ) ) } ]

It answers a dictionary from the name of each output to its values. With tensors, nothing is copied but what you ask for, and you close them:

	| session input results |
	session := ORTSession onFile: 'model.onnx'.
	input := ORTTensor from: #( #( 1 2 ) #( 3 4 ) ) type: #float.
	results := session run: { 'x' -> input } outputs: #( 'y' ).
	(results at: 'y') values.
	results do: [ :each | each close ].
	input close.
	session close

A run blocks the whole image until it ends.

Once I am closed, running me signals an ORTClosedError, and so does closing me again. It is the same after the image was saved and started again. #reopen opens my file again.

Instance variables:
- handle: the ORTHandle of my native session
- file: where the model is, or nil when it came from bytes
- options: an ORTSessionOptions
- inputs, outputs: arrays of ORTValueInfo, in the order of the model
- inputsWithDefault: the same for the inputs that a run may leave out
"
Class {
	#name : 'ORTSession',
	#superclass : 'Object',
	#instVars : [
		'handle',
		'file',
		'options',
		'inputs',
		'outputs',
		'inputsWithDefault'
	],
	#category : 'ONNXRuntime-Sessions',
	#package : 'ONNXRuntime',
	#tag : 'Sessions'
}

{ #category : 'instance creation' }
ORTSession class >> onBytes: aByteArray [

	^ self onBytes: aByteArray options: ORTSessionOptions new
]

{ #category : 'instance creation' }
ORTSession class >> onBytes: aByteArray do: aBlock [
	"Evaluate the block with a session that is closed afterwards."

	^ (self onBytes: aByteArray) closeAfter: aBlock
]

{ #category : 'instance creation' }
ORTSession class >> onBytes: aByteArray options: anORTSessionOptions [

	^ self new
		  bytes: aByteArray options: anORTSessionOptions;
		  yourself
]

{ #category : 'instance creation' }
ORTSession class >> onFile: aFile [

	^ self onFile: aFile options: ORTSessionOptions new
]

{ #category : 'instance creation' }
ORTSession class >> onFile: aFile do: aBlock [
	"Evaluate the block with a session that is closed afterwards."

	^ (self onFile: aFile) closeAfter: aBlock
]

{ #category : 'instance creation' }
ORTSession class >> onFile: aFile options: anORTSessionOptions [

	^ self new
		  file: aFile asFileReference options: anORTSessionOptions;
		  yourself
]

{ #category : 'initialization' }
ORTSession >> bytes: aByteArray options: anORTSessionOptions [
	"The library reads as many bytes as the size says. Only a byte array has them: an ExternalAddress, although it is a subclass, points to memory of an unknown size."

	(aByteArray isMemberOf: ByteArray) ifFalse: [
		ORTError signal: ('The bytes of a model must be a ByteArray, not {1}.' format: { (aByteArray printStringLimitedTo: 100) }) ].
	options := anORTSessionOptions.
	self openWith: [ :runtime :address :out |
			runtime call: 'CreateSessionFromArray' with: {
					runtime environment.
					aByteArray.
					aByteArray size.
					address.
					out } ]
]

{ #category : 'private' }
ORTSession >> checkInputs: names [
	"The C API does not look for a missing input: an operator would read one that is not there."

	| missing |
	missing := inputs reject: [ :each | names includes: each name ] thenCollect: [ :each | each name ].
	missing ifNotEmpty: [ ORTInvalidTensorError signal: ('The model also needs these inputs: {1}' format: { (', ' join: missing) }) ]
]

{ #category : 'private' }
ORTSession >> checkOutputs: names [
	"Only dense tensors can be read: say it before the model runs."

	names ifEmpty: [ ORTInvalidTensorError signal: 'A run needs the name of at least one output.' ].
	names asSet size = names size ifFalse: [ ORTInvalidTensorError signal: 'An output is asked twice: ' , (', ' join: names) ].
	names do: [ :name |
		(outputs detect: [ :each | each name = name ] ifNone: [ self refuseName: name among: outputs called: 'output' ]) elementType ]
]

{ #category : 'closing' }
ORTSession >> close [
	"Release the model. After that I cannot run, and closing me again is an error."

	handle release
]

{ #category : 'closing' }
ORTSession >> closeAfter: aBlock [
	"Evaluate the block with me, then close me, unless the block did it."

	^ [ aBlock value: self ] ensure: [ handle releaseIfOpen ]
]

{ #category : 'running' }
ORTSession >> evaluate: aDictionary [
	"Run the model on named arrays, and answer a dictionary with nested arrays. The model says the type of each input."

	^ self evaluate: aDictionary outputs: (outputs collect: [ :each | each name ])
]

{ #category : 'running' }
ORTSession >> evaluate: aDictionary outputs: names [
	"The tensors are made with the library that opened me, which may no longer be the current one."

	| tensors runtime |
	runtime := self withAddress: [ :address :mine | mine ].
	tensors := Dictionary new.
	^ [
		  | results |
		  aDictionary asDictionary keysAndValuesDo: [ :name :values |
			  tensors at: name put: (ORTTensor from: values type: (self inputNamed: name) type in: runtime) ].
		  results := self run: tensors outputs: names.
		  [ results collect: [ :each | each asNestedArray ] ] ensure: [ results do: [ :each | each close ] ] ] ensure: [
		  tensors do: [ :each | each close ] ]
]

{ #category : 'accessing' }
ORTSession >> file [

	^ file
]

{ #category : 'initialization' }
ORTSession >> file: aFileReference options: anORTSessionOptions [

	file := aFileReference.
	options := anORTSessionOptions.
	self openFile
]

{ #category : 'private' }
ORTSession >> infoOf: aKind at: index address: anAddress runtime: aRuntime [

	| name |
	name := aRuntime stringFrom: [ :out |
			        aRuntime call: ('SessionGet{1}Name' format: { aKind }) with: {
					        anAddress.
					        index.
					        aRuntime allocator.
					        out } ].
	^ (ORTTypeReader on: aRuntime) infoNamed: name from: [ :out |
			  aRuntime call: ('SessionGet{1}TypeInfo' format: { aKind }) with: {
					  anAddress.
					  index.
					  out } ]
]

{ #category : 'private' }
ORTSession >> infosOf: aKind [
	"The functions of the C API come in groups with the same names: for the inputs, for the inputs with a default value, which it calls overridable initializers, and for the outputs."

	^ self withAddress: [ :address :runtime |
			  | count |
			  count := runtime sizeFrom: [ :out |
					           runtime call: ('SessionGet{1}Count' format: { aKind }) with: {
							           address.
							           out } ].
			  (0 to: count - 1)
				  collect: [ :index |
						  self
							  infoOf: aKind
							  at: index
							  address: address
							  runtime: runtime ]
				  as: Array ]
]

{ #category : 'private' }
ORTSession >> inputNamed: aString [

	| all |
	all := inputs , inputsWithDefault.
	^ all detect: [ :each | each name = aString ] ifNone: [ self refuseName: aString among: all called: 'input' ]
]

{ #category : 'accessing' }
ORTSession >> inputs [
	"What the model needs: an ORTValueInfo for each input that has no default value."

	^ inputs copy
]

{ #category : 'accessing' }
ORTSession >> inputsWithDefault [
	"What the model takes but does not need: an ORTValueInfo for each input that has a value in the model. A run uses that value when it is given no other."

	^ inputsWithDefault copy
]

{ #category : 'closing' }
ORTSession >> isClosed [
	"Whether my model is gone: I was closed, or the image was started again."

	^ handle isOpen not
]

{ #category : 'accessing' }
ORTSession >> metadata [

	^ self withAddress: [ :address :runtime |
			  runtime
				  use: [ :out |
						  runtime call: 'SessionGetModelMetadata' with: {
								  address.
								  out } ]
				  releasedBy: 'ReleaseModelMetadata'
				  during: [ :metadata | ORTModelMetadata at: metadata of: runtime ] ]
]

{ #category : 'private' }
ORTSession >> openFile [

	self openWith: [ :runtime :address :out |
			runtime call: 'CreateSession' with: {
					runtime environment.
					(runtime pathFrom: file).
					address.
					out } ]
]

{ #category : 'private' }
ORTSession >> openWith: aBlock [
	"The block takes the runtime, the address of the options and where to write the address of the session."

	| runtime |
	runtime := ORTRuntime current.
	runtime critical: [
			handle := options in: runtime do: [ :address |
					          runtime
						          own: (runtime addressFrom: [ :out | aBlock value: runtime value: address value: out ])
						          releasedBy: 'ReleaseSession'
						          named: 'session'
						          for: self ].
			[ self readInputsAndOutputs ] ifCurtailed: [ self close ] ]
]

{ #category : 'accessing' }
ORTSession >> options [

	^ options
]

{ #category : 'accessing' }
ORTSession >> outputs [
	"What the model answers: an ORTValueInfo for each output."

	^ outputs copy
]

{ #category : 'printing' }
ORTSession >> printOn: aStream [

	super printOn: aStream.
	handle ifNil: [ ^ self ].
	aStream
		nextPut: $(;
		nextPutAll: (file ifNil: [ 'from bytes' ] ifNotNil: [ file basename ]).
	self isClosed ifTrue: [ aStream nextPutAll: ' closed' ].
	aStream nextPut: $)
]

{ #category : 'private' }
ORTSession >> readInputsAndOutputs [

	inputs := self infosOf: 'Input'.
	inputsWithDefault := self infosOf: 'OverridableInitializer'.
	outputs := self infosOf: 'Output'
]

{ #category : 'private' }
ORTSession >> refuseName: aString among: infos called: aKind [

	ORTInvalidTensorError signal: ('The model has no {1} named {2}. It has: {3}' format: {
				 aKind.
				 aString printString.
				 (', ' join: (infos collect: [ :each | each name ])) })
]

{ #category : 'closing' }
ORTSession >> reopen [
	"Open my file again, after I was closed or the image was started again."

	file ifNil: [ ORTClosedError signal: 'This session was opened from bytes: give them again to a new session.' ].
	handle releaseIfOpen.
	self openFile
]

{ #category : 'running' }
ORTSession >> run: aDictionary [
	"Run the model on named tensors, and answer a dictionary with a tensor for each output. The caller closes them all."

	^ self run: aDictionary outputs: (outputs collect: [ :each | each name ])
]

{ #category : 'running' }
ORTSession >> run: aDictionary outputs: names [
	"The same for some of the outputs. The model then computes only what they need."

	| inputNames tensors |
	self checkOutputs: names.
	inputNames := aDictionary asDictionary keys.
	tensors := inputNames collect: [ :name | self tensorFrom: (aDictionary asDictionary at: name) for: name ].
	self checkInputs: inputNames.
	^ self withAddress: [ :address :runtime |
			  | results |
			  results := ByteArray new: names size * ExternalAddress wordSize.
			  runtime withCStrings: inputNames do: [ :inputPointers |
					  runtime withCStrings: names do: [ :outputPointers |
							  runtime call: 'Run' with: {
									  address.
									  nil.
									  inputPointers.
									  (runtime pointersTo: (tensors collect: [ :each | each addressFor: runtime ])).
									  tensors size.
									  outputPointers.
									  names size.
									  results } ] ].
			  self tensorsNamed: names at: results of: runtime ]
]

{ #category : 'private' }
ORTSession >> tensorFrom: anObject for: aString [
	"Check that an input exists, that its type is supported and that it was given a tensor."

	(self inputNamed: aString) elementType.
	(anObject isKindOf: ORTTensor) ifFalse: [
			ORTInvalidTensorError signal: ('The input {1} needs an ORTTensor, not {2}. To give arrays, use #evaluate:.' format: {
						 aString.
						 (anObject printStringLimitedTo: 100) }) ].
	^ anObject
]

{ #category : 'private' }
ORTSession >> tensorsNamed: names at: bytes of: aRuntime [
	"The results of a run, which are mine to release: when one of them cannot be read, I release them all."

	| addresses tensors |
	addresses := (1 to: names size) collect: [ :index | bytes pointerAt: index - 1 * ExternalAddress wordSize + 1 ].
	tensors := OrderedCollection new.
	[ addresses do: [ :each | tensors add: (ORTTensor onAddress: each of: aRuntime) ] ] ifCurtailed: [
			tensors do: [ :each | each close ].
			(addresses allButFirst: tensors size + 1) do: [ :each | aRuntime call: 'ReleaseValue' with: { each } ] ].
	^ OrderedDictionary newFromKeys: names andValues: tensors
]

{ #category : 'calling' }
ORTSession >> withAddress: aBlock [
	"Evaluate the block with my address and my runtime, while nobody can close me."

	| runtime |
	runtime := handle runtime.
	^ runtime critical: [ aBlock value: handle address value: runtime ]
]
