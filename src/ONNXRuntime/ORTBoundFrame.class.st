"
I reserve the binding, inputs and outputs of one RunWithBinding until its result is copied or discarded. Computed fixed outputs need no new OrtValue. If the graph returns an input directly, the runtime can return its storage instead of writing the bound output. I fetch the result and copy it to the reserved target.

Example:

	frame := binding prepare.
	frame argumentsWithOptions: nil
"
Class {
	#name : 'ORTBoundFrame',
	#superclass : 'ORTRunFrame',
	#instVars : [
		'owner',
		'binding',
		'reads',
		'writes',
		'targets',
		'directOutputs'
	],
	#category : 'ONNXRuntime-Sessions',
	#package : 'ONNXRuntime',
	#tag : 'Sessions'
}

{ #category : 'calling' }
ORTBoundFrame >> argumentsWithOptions: options [

	^ {
		  session.
		  options.
		  binding }
]

{ #category : 'initialization' }
ORTBoundFrame >> bindInputs: feeds outputs: outputs [

	runtime call: 'ClearBoundInputs' with: { binding }.
	runtime call: 'ClearBoundOutputs' with: { binding }.
	feeds keysAndValuesDo: [ :name :each |
			each isAbsent ifFalse: [
					runtime call: 'BindInput' with: {
							binding.
							(runtime cStringFrom: name).
							(each addressFor: runtime) } ] ].
	outputs keysDo: [ :name |
			| bytes |
			bytes := runtime cStringFrom: name.
			((targets includesKey: name) and: [ (directOutputs includes: name) not ])
				ifTrue: [
						runtime call: 'BindOutput' with: {
								binding.
								bytes.
								(targets at: name) key } ]
				ifFalse: [
						runtime call: 'BindOutputToDevice' with: {
								binding.
								bytes.
								runtime cpuMemoryInfo } ] ]
]

{ #category : 'converting' }
ORTBoundFrame >> convert: values [

	| copied |
	values ifNotEmpty: [
			self copyDirectOutputs: values.
			^ ORTRunFrame convert: values ].
	copied := OrderedDictionary new.
	targets keysAndValuesDo: [ :name :pair |
			| type |
			type := pair value.
			copied at: name copy put: (type nest: (type valuesFrom: pair key of: runtime)) ].
	^ copied
]

{ #category : 'private' }
ORTBoundFrame >> copyDirectOutputs: values [

	directOutputs do: [ :name |
			ORTError atOutput: name during: [
					| actual target type |
					actual := values at: name.
					target := targets at: name.
					type := target value.
					type checkType: actual valueType.
					type elementType fill: target key with: actual bytes of: runtime ] ]
]

{ #category : 'private' }
ORTBoundFrame >> fetchOutputs [

	| count array |
	count := ByteArray new: 8.
	array := runtime addressFrom: [ :out |
			         runtime call: 'GetBoundOutputValues' with: {
					         binding.
					         runtime allocator.
					         out.
					         count } ].
	[
		| size |
		size := count uint64AtOffset: 0.
		size = outputInfos size ifFalse: [
				1 to: size do: [ :i | runtime call: 'ReleaseValue' with: { (array pointerAt: i - 1 * ExternalAddress wordSize + 1) } ].
				ORTInvalidValueError signal: 'Wrong number of bound outputs' ].
		results := ByteArray new: size * ExternalAddress wordSize.
		LibC memCopy: array to: results tfPointerAddress size: results size ] ensure: [
			runtime call: 'AllocatorFree' with: {
					runtime allocator.
					array } ]
]

{ #category : 'outputs' }
ORTBoundFrame >> finishWithSuccess: success [

	writes do: [ :each | each endWrite: success ].
	reads reverseDo: [ :each | each letGo ].
	owner finished: success
]

{ #category : 'calling' }
ORTBoundFrame >> functionName [

	^ 'RunWithBinding'
]

{ #category : 'testing' }
ORTBoundFrame >> hasDirectOutputs [

	^ directOutputs isNotEmpty
]

{ #category : 'outputs' }
ORTBoundFrame >> releaseOutputs [

	results ifNotNil: [ super releaseOutputs ]
]

{ #category : 'initialization' }
ORTBoundFrame >> reserve: tensor named: name [

	| storage address |
	storage := tensor storageFor: runtime.
	address := storage beginWrite.
	writes at: name put: storage.
	targets at: name put: address -> tensor valueType
]

{ #category : 'initialization' }
ORTBoundFrame >> reserve: aHandle owner: aBinding [

	reads := OrderedCollection new.
	writes := OrderedDictionary new.
	owner := aBinding.
	binding := aHandle hold.
	reads add: aHandle
]

{ #category : 'initialization' }
ORTBoundFrame >> reserveInputs: feeds [

	directOutputs := targets keys select: [ :name | feeds includesKey: name ].
	feeds do: [ :each |
			each isAbsent ifFalse: [
					| storage |
					storage := each handleFor: runtime.
					storage hold.
					reads add: storage ] ]
]

{ #category : 'initialization' }
ORTBoundFrame >> reserveOutputs: outputs [
	"Reserve every available target even if one is closed. Unwinding invalidates all of them together."

	| failure |
	targets := OrderedDictionary new.
	outputs keysAndValuesDo: [ :name :tensor |
			tensor ifNotNil: [
					[ ORTError atOutput: name during: [ self reserve: tensor named: name ] ]
						on: ORTError
						do: [ :error | failure ifNil: [ failure := error ] ] ] ].
	failure ifNotNil: [ failure signal ].
	outputInfos := outputs keys collect: [ :name | owner outputNamed: name ]
]

{ #category : 'outputs' }
ORTBoundFrame >> takeOutputs [

	(targets size = outputInfos size and: [ self hasDirectOutputs not ]) ifTrue: [ ^ #(  ) ].
	self fetchOutputs.
	^ super takeOutputs
]
