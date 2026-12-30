"
I am a model, loaded and ready to run. I come from a file or from the bytes of one.

Example, with Pharo objects:

	ORTSession onFile: 'model.onnx' do: [ :session |
		session evaluate: { 'x' -> #( #( 1 2 ) #( 3 4 ) ) } ]

It answers a dictionary from the name of each output to its value. My inputs and outputs say what each value is:

- a tensor is nested arrays, or a single value
- a sequence is an array of its values
- a map is a dictionary
- an optional value that is absent is nil

With native values, nothing is copied but what you ask for, and you close them:

	| session input results |
	session := ORTSession onFile: 'model.onnx'.
	input := ORTTensor from: #( #( 1 2 ) #( 3 4 ) ) type: #float.
	results := session run: { 'x' -> input } outputs: #( 'y' ).
	(results at: 'y') asPharoValue.
	results do: [ :each | each close ].
	input close.
	session close

These messages stop the whole image until the run ends. #evaluateAsync: and #runAsync: take the same arguments and answer an ORTRun at once. The image goes on, and the run can be cancelled:

	run := session evaluateAsync: { 'x' -> #( #( 1 2 ) #( 3 4 ) ) }.
	run wait

The opening of a large model takes a while. #onFile: and #onBytes: stop only the process that sends them, and the others go on. #onFileAsync: and #onBytesAsync: answer an ORTOpening at once, for a process that must not stop either, such as the one of the user interface:

	opening := ORTSession onFileAsync: 'model.onnx'.
	session := opening wait

Once I am closed, running me signals an ORTClosedError, and so does closing me again. It is the same after the image was saved and started again. #reopen opens my file again.

Instance variables:
- handle: the ORTHandle of my native session
- file: where the model is, or nil when it came from bytes
- options: a copy of the ORTSessionOptions that were given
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
	"The process that sends this waits until the model is open. The others go on. The bytes are not copied: nobody may change them meanwhile."

	^ (self onBytesAsync: aByteArray options: anORTSessionOptions) waitOrDiscard
]

{ #category : 'opening in the background' }
ORTSession class >> onBytesAsync: aByteArray [

	^ self onBytesAsync: aByteArray options: ORTSessionOptions new
]

{ #category : 'opening in the background' }
ORTSession class >> onBytesAsync: aByteArray options: anORTSessionOptions [
	"The same as #onFileAsync:options:. The bytes are not copied: do not change them before the opening ended."

	^ self new openBytes: aByteArray options: anORTSessionOptions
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
	"The process that sends this waits until the model is open. The others go on."

	^ (self onFileAsync: aFile options: anORTSessionOptions) waitOrDiscard
]

{ #category : 'opening in the background' }
ORTSession class >> onFileAsync: aFile [

	^ self onFileAsync: aFile options: ORTSessionOptions new
]

{ #category : 'opening in the background' }
ORTSession class >> onFileAsync: aFile options: anORTSessionOptions [
	"Answer at once an ORTOpening. Its message #wait answers the session, or signals what went wrong."

	^ self new openFile: aFile asFileReference options: anORTSessionOptions
]

{ #category : 'binding' }
ORTSession >> binding [

	^ ORTBinding new
		  session: self handle: handle;
		  yourself
]

{ #category : 'private' }
ORTSession >> checkInputs: names [
	"The C API does not look for a missing input: an operator would read one that is not there."

	| missing |
	missing := inputs reject: [ :each | names includes: each name ].
	missing ifEmpty: [ ^ self ].
	ORTInvalidValueError signal: (String streamContents: [ :stream |
				 stream
					 nextPutAll: 'The model also needs these inputs: ';
					 nextPutAll: (', ' join: (missing collect: [ :each | each name ])).
				 (missing anySatisfy: [ :each | each isOptional ]) ifTrue: [
					 stream nextPutAll: '. Give nil for an optional value that is absent.' ] ])
]

{ #category : 'private' }
ORTSession >> checkOutputs: names [
	"Say before the model runs what cannot be read after it."

	names ifEmpty: [ ORTInvalidValueError signal: 'A run needs the name of at least one output.' ].
	names asSet size = names size ifFalse: [ ORTInvalidValueError signal: 'An output is asked twice: ' , (', ' join: names) ].
	names do: [ :name | ORTError atOutput: name during: [ (self outputNamed: name) valueType checkSupported ] ]
]

{ #category : 'closing' }
ORTSession >> close [
	"Release the model. After that I cannot run, and closing me again is an error."

	handle release
]

{ #category : 'closing' }
ORTSession >> closeAfter: aBlock [
	"Evaluate the block with me, then close me, unless the block did it."

	^ [ aBlock value: self ] ensure: [ self closeIfOpen ]
]

{ #category : 'closing' }
ORTSession >> closeIfOpen [

	handle releaseIfOpen
]

{ #category : 'private - opening' }
ORTSession >> copyOfOptions: anORTSessionOptions [
	"Whoever gave me the options can change them and open another model with them. Mine stay as they were, also for #reopen."

	(anORTSessionOptions isKindOf: ORTSessionOptions) ifFalse: [
			ORTError signal:
				('The options of a session must be an ORTSessionOptions, not {1}.' format: { (anORTSessionOptions printStringLimitedTo: 100) }) ].
	^ anORTSessionOptions copy
]

{ #category : 'running' }
ORTSession >> evaluate: aDictionary [
	"Run the model on Pharo objects, and answer a dictionary with Pharo objects. The model says the type of each input. A tensor is nested arrays, a sequence is an array of its values, a map is a dictionary, and an absent optional value is nil."

	^ self evaluate: aDictionary outputs: (outputs collect: [ :each | each name ])
]

{ #category : 'running' }
ORTSession >> evaluate: aDictionary outputs: names [

	^ self withValuesOf: aDictionary do: [ :values | ORTRunFrame pharoValuesOf: (self run: values outputs: names) ]
]

{ #category : 'running in the background' }
ORTSession >> evaluateAsync: aDictionary [
	"The same as #evaluate:, but answer at once an ORTRun, and let the image work while the model runs. What is wrong with the names or the values is signaled here, and what goes wrong later by #wait of the run. The inputs are copied before I answer: change your objects as you like."

	^ self evaluateAsync: aDictionary outputs: (outputs collect: [ :each | each name ])
]

{ #category : 'running in the background' }
ORTSession >> evaluateAsync: aDictionary outputs: names [

	^ self withValuesOf: aDictionary do: [ :values | self submit: values outputs: names answeringNativeValues: false ]
]

{ #category : 'accessing' }
ORTSession >> file [

	^ file
]

{ #category : 'private' }
ORTSession >> frameFor: aDictionary outputs: names [
	"The caller holds the mutex of my runtime."

	| runtime |
	runtime := handle runtime.
	^ ORTRunFrame new
		  runtime: runtime session: handle address;
		  inputs: (aDictionary associations collect: [ :each | ORTError atInput: each key during: [ each value addressFor: runtime ] ])
		  named: aDictionary keys;
		  outputs: (names collect: [ :each | self outputNamed: each ]);
		  yourself
]

{ #category : 'private' }
ORTSession >> infoOf: aKind at: index address: anAddress runtime: aRuntime [

	| name type |
	name := aRuntime stringFrom: [ :out |
			        aRuntime call: ('SessionGet{1}Name' format: { aKind }) with: {
					        anAddress.
					        index.
					        aRuntime allocator.
					        out } ].
	type := (ORTTypeReader on: aRuntime) typeFrom: [ :out |
			        aRuntime call: ('SessionGet{1}TypeInfo' format: { aKind }) with: {
					        anAddress.
					        index.
					        out } ].
	^ ORTValueInfo new
		  name: name valueType: type;
		  yourself
]

{ #category : 'private - opening' }
ORTSession >> infosOf: aKind at: anORTHandle [
	"An old model can have thousands of inputs with a default value, so let other processes work between two of them."

	^ anORTHandle holdDuring: [ :address :runtime |
			  | count |
			  count := runtime sizeFrom: [ :out |
					           runtime call: ('SessionGet{1}Count' format: { aKind }) with: {
							           address.
							           out } ].
			  (0 to: count - 1)
				  collect: [ :index |
						  Processor yield.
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

{ #category : 'private' }
ORTSession >> inputsFrom: aDictionary outputs: names [
	"The native values by name, once everything is checked. The C API takes no absent value: leaving it out says that it is absent."

	| values |
	self checkOutputs: names.
	values := OrderedDictionary new.
	aDictionary asDictionary keysAndValuesDo: [ :name :object | values at: name put: (self valueFrom: object for: name) ].
	self checkInputs: values keys.
	^ values reject: [ :each | each isAbsent ]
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

{ #category : 'private - opening' }
ORTSession >> openBytes: aByteArray options: anORTSessionOptions [
	"The library reads as many bytes as the size says. Only a byte array has them: an ExternalAddress, although it is a subclass, points to memory of an unknown size."

	(aByteArray isMemberOf: ByteArray) ifFalse: [
		ORTError signal: ('The bytes of a model must be a ByteArray, not {1}.' format: { (aByteArray printStringLimitedTo: 100) }) ].
	options := self copyOfOptions: anORTSessionOptions.
	^ self
		  openWith: 'CreateSessionFromArray'
		  source: {
				  aByteArray.
				  aByteArray size }
		  in: ORTRuntime current
]

{ #category : 'private - opening' }
ORTSession >> openFile [

	| runtime |
	runtime := ORTRuntime current.
	^ self openWith: 'CreateSession' source: { (runtime pathFrom: file) } in: runtime
]

{ #category : 'private - opening' }
ORTSession >> openFile: aFileReference options: anORTSessionOptions [

	file := aFileReference.
	options := self copyOfOptions: anORTSessionOptions.
	^ self openFile
]

{ #category : 'private - opening' }
ORTSession >> openWith: aFunctionName source: arguments in: aRuntime [
	"Answer the ORTOpening, which is in the queue already."

	^ ORTOpening new
		  session: self
		  function: aFunctionName
		  source: arguments
		  runtime: aRuntime;
		  submit;
		  yourself
]

{ #category : 'private - opening' }
ORTSession >> openedAt: anORTHandle with: infos [
	"The model is open. The infos are what #valueInfosAt: answered."

	handle := anORTHandle.
	inputs := infos at: 1.
	inputsWithDefault := infos at: 2.
	outputs := infos at: 3
]

{ #category : 'accessing' }
ORTSession >> options [
	"What I was opened with. It is a copy of what was given."

	^ options
]

{ #category : 'private' }
ORTSession >> outputNamed: aString [

	^ outputs detect: [ :each | each name = aString ] ifNone: [ self refuseName: aString among: outputs called: 'output' ]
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
ORTSession >> refuseName: aString among: infos called: aKind [

	ORTInvalidValueError signal: ('The model has no {1} named {2}. It has: {3}' format: {
				 aKind.
				 aString printString.
				 (', ' join: (infos collect: [ :each | each name ])) })
]

{ #category : 'closing' }
ORTSession >> reopen [
	"Open my file again, after I was closed or the image was started again. The process that sends this waits, and the others go on."

	file ifNil: [ ORTClosedError signal: 'This session was opened from bytes: give them again to a new session.' ].
	self closeIfOpen.
	self openFile waitOrDiscard
]

{ #category : 'running' }
ORTSession >> run: aDictionary [
	"Run the model on native values, and answer a dictionary with a native value for each output. The caller closes them all."

	^ self run: aDictionary outputs: (outputs collect: [ :each | each name ])
]

{ #category : 'running' }
ORTSession >> run: aDictionary outputs: names [
	"The same for some of the outputs. The model then computes only what they need."

	| values runtime |
	values := self inputsFrom: aDictionary outputs: names.
	runtime := handle runtime.
	^ runtime complete: [
			  runtime critical: [
					  | frame results |
					  frame := self frameFor: values outputs: names.
					  runtime call: 'Run' with: (frame argumentsWithOptions: nil).
					  results := frame takeOutputs.
					  values do: [ :each | (each handleFor: runtime) share ].
					  results ] ]
]

{ #category : 'running in the background' }
ORTSession >> runAsync: aDictionary [
	"The same as #run:, but answer at once an ORTRun, and let the image work while the model runs. The run keeps the memory of the inputs and mine: we can be closed before it ends. Whoever waits for the results closes them."

	^ self runAsync: aDictionary outputs: (outputs collect: [ :each | each name ])
]

{ #category : 'running in the background' }
ORTSession >> runAsync: aDictionary outputs: names [

	^ self submit: aDictionary outputs: names answeringNativeValues: true
]

{ #category : 'private' }
ORTSession >> submit: aDictionary outputs: names answeringNativeValues: aBoolean [
	"The frame asks for every address, so an error comes before anything is held. The refusal is signaled without the mutex: a debugger could stay open on it."

	| values runtime run refusal |
	values := self inputsFrom: aDictionary outputs: names.
	runtime := handle runtime.
	run := ORTRun new.
	refusal := runtime critical: [
			           run frame: (self frameFor: values outputs: names) answersNativeValues: aBoolean.
			           run submitHolding: (values values collect: [ :each | each handleFor: runtime ]) , { handle } ].
	refusal ifNotNil: [ ORTRunRefusedError signal: refusal ].
	^ run
]

{ #category : 'private' }
ORTSession >> valueFrom: anObject for: aString [
	"The native value for this input, once it is checked against what the model declares."

	| type value |
	type := (self inputNamed: aString) valueType.
	^ ORTError atInput: aString during: [
			  type checkSupported.
			  value := (anObject isNil and: [ type isOptional ])
				           ifTrue: [ ORTAbsentValue of: type ]
				           ifFalse: [ anObject ].
			  (value isKindOf: ORTValue) ifFalse: [
					  ORTInvalidValueError signal:
						  ('It must be an ORTValue of the type {1}, not {2}. To give Pharo objects, use #evaluate:.' format: {
								   type description.
								   (anObject printStringLimitedTo: 100) }) ].
			  (value isAbsent and: [ type isOptional not ]) ifTrue: [ type refuse: value inputDescription ].
			  type check: value.
			  value ]
]

{ #category : 'private - opening' }
ORTSession >> valueInfosAt: anORTHandle [
	"What the model says of its inputs, of its inputs with a default value, and of its outputs. The functions of the C API come in groups with the same names for them. It calls the inputs with a default value overridable initializers."

	^ #( 'Input' 'OverridableInitializer' 'Output' ) collect: [ :kind | self infosOf: kind at: anORTHandle ]
]

{ #category : 'private' }
ORTSession >> valueOf: anObject for: aString in: aRuntime [
	"A native value for this input, made of Pharo objects."

	| type |
	type := (self inputNamed: aString) valueType.
	^ ORTError atInput: aString during: [
			  type checkSupported.
			  type valueFrom: anObject in: aRuntime ]
]

{ #category : 'calling' }
ORTSession >> withAddress: aBlock [
	"Evaluate the block with my address and my runtime. When another process closes me meanwhile, the model stays until the block returns."

	^ handle holdDuring: aBlock
]

{ #category : 'private' }
ORTSession >> withValuesOf: aDictionary do: aBlock [
	"Evaluate the block with the native values of these Pharo objects, which are closed afterwards. They are made with the library that opened me, which may no longer be the current one. When this process is terminated, the dictionary must not be half changed."

	| values runtime |
	runtime := self withAddress: [ :address :mine | mine ].
	values := OrderedDictionary new.
	^ [
		  aDictionary asDictionary keysAndValuesDo: [ :name :object |
				  | value |
				  value := self valueOf: object for: name in: runtime.
				  runtime complete: [ values at: name put: value ] ].
		  aBlock value: values ] ensure: [ values do: [ :each | each close ] ]
]
