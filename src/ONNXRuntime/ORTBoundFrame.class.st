"
I reserve the binding, inputs and outputs of one RunWithBinding until its result is copied or discarded. My fixed outputs need no new OrtValue.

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
		'targets'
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
			targets
				at: name
				ifPresent: [ :pair |
						runtime call: 'BindOutput' with: {
								binding.
								(runtime cStringFrom: name).
								pair key } ]
				ifAbsent: [
						runtime call: 'BindOutputToDevice' with: {
								binding.
								(runtime cStringFrom: name).
								runtime cpuMemoryInfo } ] ]
]

{ #category : 'converting' }
ORTBoundFrame >> convert: values [

	| copied |
	values ifNotEmpty: [ ^ ORTRunFrame convert: values ].
	copied := OrderedDictionary new.
	targets keysAndValuesDo: [ :name :pair |
			| type |
			type := pair value.
			copied at: name put: (type nest: (type valuesFrom: pair key of: runtime)) ].
	^ copied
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

{ #category : 'outputs' }
ORTBoundFrame >> releaseOutputs [

	results ifNotNil: [ super releaseOutputs ]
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

	feeds do: [ :each |
			each isAbsent ifFalse: [
					| storage |
					storage := each handleFor: runtime.
					storage hold.
					reads add: storage ] ]
]

{ #category : 'initialization' }
ORTBoundFrame >> reserveOutputs: outputs [

	targets := OrderedDictionary new.
	outputs keysAndValuesDo: [ :name :tensor |
			tensor ifNotNil: [
					| storage |
					storage := tensor storageFor: runtime.
					targets at: name put: storage beginWrite -> tensor valueType.
					writes at: name put: storage ] ].
	outputInfos := outputs keys collect: [ :name | owner outputNamed: name ]
]

{ #category : 'outputs' }
ORTBoundFrame >> takeOutputs [
	"Fixed outputs are already available at the reserved addresses."

	targets size = outputInfos size ifTrue: [ ^ #(  ) ].
	self fetchOutputs.
	^ super takeOutputs
]
