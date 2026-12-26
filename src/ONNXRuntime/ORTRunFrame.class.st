"
I am the memory that one call of the function Run reads and writes: the names of the inputs and the outputs, the addresses of the inputs, and the place for the addresses of the outputs. The function uses them until it returns, so whoever calls it keeps me until then.

The outputs that the function wrote belong to me until #takeOutputs. It makes objects of them, or releases them all when one cannot be read.

Example:

	frame := ORTRunFrame new
		runtime: runtime session: address;
		inputs: addresses named: #( 'x' );
		outputs: infos;
		yourself.
	runtime call: 'Run' with: (frame argumentsWithOptions: nil).
	frame takeOutputs

Instance variables:
- runtime: the ORTRuntime
- session: the address of the session
- inputs: an array of pointers to the inputs
- inputNames, outputNames: associations from an array of pointers to the byte array that holds the C strings
- inputCount: how many inputs there are
- outputInfos: an ORTValueInfo for each output
- results: an array of pointers, null before the call, to the outputs that I still own
"
Class {
	#name : 'ORTRunFrame',
	#superclass : 'Object',
	#instVars : [
		'runtime',
		'session',
		'inputs',
		'inputNames',
		'inputCount',
		'outputInfos',
		'outputNames',
		'results'
	],
	#category : 'ONNXRuntime-Sessions',
	#package : 'ONNXRuntime',
	#tag : 'Sessions'
}

{ #category : 'converting' }
ORTRunFrame class >> convert: aDictionary [
	"The same outputs as Pharo objects. The native ones stay open."

	| values |
	values := OrderedDictionary new.
	aDictionary keysAndValuesDo: [ :output :value |
		values at: output put: (ORTError atOutput: output during: [ value asPharoValue ]) ].
	^ values
]

{ #category : 'converting' }
ORTRunFrame class >> pharoValuesOf: aDictionary [
	"The same outputs as Pharo objects. The native ones are closed."

	^ [ self convert: aDictionary ] ensure: [ aDictionary do: [ :each | each close ] ]
]

{ #category : 'calling' }
ORTRunFrame >> argumentsWithOptions: anAddress [
	"The arguments of the function Run. Without options, the address is nil."

	^ {
		  session.
		  anAddress.
		  inputNames key.
		  inputs.
		  inputCount.
		  outputNames key.
		  outputInfos size.
		  results }
]

{ #category : 'converting' }
ORTRunFrame >> convert: values [

	^ self class convert: values
]

{ #category : 'calling' }
ORTRunFrame >> functionName [

	^ 'Run'
]

{ #category : 'initialization' }
ORTRunFrame >> inputs: addresses named: names [

	inputs := runtime pointersTo: addresses.
	inputCount := addresses size.
	inputNames := runtime cStringArrayFrom: names
]

{ #category : 'initialization' }
ORTRunFrame >> outputs: aCollection [
	"An ORTValueInfo for each output that the run gives."

	outputInfos := aCollection.
	outputNames := runtime cStringArrayFrom: (aCollection collect: [ :each | each name ]).
	results := ByteArray new: aCollection size * ExternalAddress wordSize
]

{ #category : 'outputs' }
ORTRunFrame >> releaseOutputs [
	"Release the outputs that nobody took."

	1 to: outputInfos size do: [ :index |
			| address |
			address := self takeAddressAt: index.
			address isNull ifFalse: [ runtime call: 'ReleaseValue' with: { address } ] ]
]

{ #category : 'accessing' }
ORTRunFrame >> runtime [

	^ runtime
]

{ #category : 'initialization' }
ORTRunFrame >> runtime: aRuntime session: anAddress [

	runtime := aRuntime.
	session := anAddress
]

{ #category : 'private' }
ORTRunFrame >> takeAddressAt: anIndex [
	"The address of an output, which is no longer mine."

	| offset address |
	offset := anIndex - 1 * ExternalAddress wordSize + 1.
	address := results pointerAt: offset.
	results pointerAt: offset put: ExternalAddress null.
	^ address
]

{ #category : 'outputs' }
ORTRunFrame >> takeOutputs [
	"A dictionary from the name of each output to its ORTValue, which belongs to the caller. When one of them cannot be read, I release them all. The caller sends this in ORTRuntime>>#complete:."

	| values |
	values := OrderedDictionary new.
	[
		outputInfos withIndexDo: [ :info :index |
				values
					at: info name copy
					put:
					(ORTError
						 atOutput: info name
						 during: [ ORTValue onAddress: (self takeAddressAt: index) of: runtime declaredAs: info valueType ]) ] ] ifCurtailed: [
			values do: [ :each | each close ].
			self releaseOutputs ].
	^ values
]
