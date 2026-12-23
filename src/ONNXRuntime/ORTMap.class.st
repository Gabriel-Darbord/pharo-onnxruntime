"
I am a map in the memory of ONNX Runtime: a value for each key.

Example:

	map := ORTMap from: { 'cat' -> 0.75. 'dog' -> 0.25 } asDictionary keyType: #string valueType: #float.
	map keys.          ""#('cat' 'dog')""
	map values.        ""#(0.75 0.25)""
	map asPharoValue.  ""a Dictionary""
	map close

My keys are int64 numbers or strings, in the order of the library. My values are int64, float or double numbers, or strings.

Instance variables:
- valueType: my ORTMapType
"
Class {
	#name : 'ORTMap',
	#superclass : 'ORTValue',
	#instVars : [
		'valueType'
	],
	#category : 'ONNXRuntime-Values',
	#package : 'ONNXRuntime',
	#tag : 'Values'
}

{ #category : 'instance creation' }
ORTMap class >> from: aDictionary keyType: aKeySymbol valueType: aValueSymbol [
	"A map with keys of the type #string or #int64, and values of the type #string, #int64, #float or #double."

	^ (ORTMapType from: aKeySymbol to: aValueSymbol) valueFrom: aDictionary in: ORTRuntime current
]

{ #category : 'instance creation' }
ORTMap class >> from: aDictionary keyType: aKeySymbol valueType: aValueSymbol do: aBlock [
	"Evaluate the block with a map that is closed afterwards."

	^ (self from: aDictionary keyType: aKeySymbol valueType: aValueSymbol) closeAfter: aBlock
]

{ #category : 'private' }
ORTMap class >> from: aDictionary type: aMapType in: aRuntime [

	aMapType checkSupported.
	^ self new
		  dictionary: aDictionary type: aMapType in: aRuntime;
		  yourself
]

{ #category : 'initialization' }
ORTMap >> address: anAddress of: aRuntime type: aMapType [
	"Take a native map of this type."

	valueType := aMapType.
	self own: anAddress of: aRuntime
]

{ #category : 'converting' }
ORTMap >> asPharoValue [

	^ self withAddress: [ :address :runtime | valueType readFrom: address of: runtime ]
]

{ #category : 'private' }
ORTMap >> checkKeys: keys [
	"The library keeps only one of two equal keys, and says nothing. A dictionary that compares its keys in another way may have both."

	keys asSet size = keys size ifTrue: [ ^ self ].
	ORTInvalidValueError signal:
		('A map cannot have the key {1} twice.' format: { (keys detect: [ :each | (keys occurrencesOf: each) > 1 ]) printString })
]

{ #category : 'initialization' }
ORTMap >> dictionary: aDictionary type: aMapType in: aRuntime [
	"The C API makes a map from a tensor of keys and a tensor of values, in the same order, and copies them."

	| keys |
	valueType := aMapType.
	keys := aDictionary keys asArray.
	self checkKeys: keys.
	(self
		 partFrom: keys
		 type: aMapType keyType
		 keys: keys
		 in: aRuntime) closeAfter: [ :keyTensor |
			(self
				 partFrom: (keys collect: [ :each | aDictionary at: each ])
				 type: aMapType itemType type
				 keys: keys
				 in: aRuntime) closeAfter: [ :valueTensor |
					aRuntime critical: [
							self
								own: (aRuntime makeValue: 'ONNX_TYPE_MAP' from: {
											 (keyTensor addressFor: aRuntime).
											 (valueTensor addressFor: aRuntime) })
								of: aRuntime ] ] ]
]

{ #category : 'accessing' }
ORTMap >> keys [
	"A copy of my keys, in the order of the library."

	^ self withAddress: [ :address :runtime | valueType readKeysFrom: address of: runtime ]
]

{ #category : 'private' }
ORTMap >> kind [

	^ 'map'
]

{ #category : 'private' }
ORTMap >> partFrom: anArray type: aSymbol keys: keys in: aRuntime [
	"The tensor of the keys, or the one of the values. The type refuses an element without saying where it is, so I say its key."

	| type |
	type := ORTElementType named: aSymbol.
	anArray with: keys do: [ :each :key | ORTError atItem: key during: [ type check: each ] ].
	^ ORTTensor
		  fromArray: anArray
		  shape: { anArray size }
		  type: aSymbol
		  in: aRuntime
]

{ #category : 'accessing' }
ORTMap >> size [
	"How many keys I have."

	^ self keys size
]

{ #category : 'accessing' }
ORTMap >> valueType [

	^ valueType
]

{ #category : 'accessing' }
ORTMap >> values [
	"A copy of my values, in the order of my keys."

	^ self withAddress: [ :address :runtime | valueType readValuesFrom: address of: runtime ]
]
