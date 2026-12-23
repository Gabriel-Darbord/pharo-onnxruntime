"
I am the type of a map: a value for each key. In Pharo it is a dictionary. The keys are int64 numbers or strings. The values are int64, float or double numbers, or strings.

Example:

	type := ORTMapType from: #string to: #float.
	type description.   ""'map(string,tensor(float))'""
	type keyType.       ""#string""
	type itemType type. ""#float""

ONNX declares the values of a map as tensors, although each one is a single value.

Instance variables:
- keyCode: the number of the type of the keys in the C API
- itemType: the ORTTensorType of the values
"
Class {
	#name : 'ORTMapType',
	#superclass : 'ORTValueType',
	#instVars : [
		'keyCode',
		'itemType'
	],
	#category : 'ONNXRuntime-Types',
	#package : 'ONNXRuntime',
	#tag : 'Types'
}

{ #category : 'instance creation' }
ORTMapType class >> from: aKeySymbol to: aValueSymbol [
	"The type of the maps with these keys and values, such as #string and #float."

	^ self keyCode: (ORTElementType named: aKeySymbol) code itemType: (ORTTensorType named: aValueSymbol)
]

{ #category : 'instance creation' }
ORTMapType class >> keyCode: anInteger itemType: aValueType [

	^ self new
		  keyCode: anInteger itemType: aValueType;
		  yourself
]

{ #category : 'checking' }
ORTMapType >> checkType: aValueType [

	aValueType description = self description ifFalse: [ self refuse: aValueType description ]
]

{ #category : 'accessing' }
ORTMapType >> description [

	^ 'map({1},{2})' format: {
			  self keyType.
			  itemType description }
]

{ #category : 'testing' }
ORTMapType >> isMap [

	^ true
]

{ #category : 'testing' }
ORTMapType >> isSupported [
	"The library has no other map."

	^ (#( #string #int64 ) includes: self keyType) and: [
		  itemType isTensor and: [ itemType isSupported and: [ #( #string #int64 #float #double ) includes: itemType elementType name ] ] ]
]

{ #category : 'accessing' }
ORTMapType >> itemType [
	"The type of the values. ONNX declares each one as a tensor without a dimension."

	^ itemType
]

{ #category : 'initialization' }
ORTMapType >> keyCode: anInteger itemType: aValueType [

	keyCode := anInteger.
	itemType := aValueType
]

{ #category : 'accessing' }
ORTMapType >> keyType [
	"The name of the type of the keys, #string or #int64."

	^ ORTElementType nameOfCode: keyCode
]

{ #category : 'converting' }
ORTMapType >> readFrom: anAddress of: aRuntime [

	^ Dictionary newFromKeys: (self readKeysFrom: anAddress of: aRuntime) andValues: (self readValuesFrom: anAddress of: aRuntime)
]

{ #category : 'converting' }
ORTMapType >> readKeysFrom: anAddress of: aRuntime [
	"The library copies the keys into a tensor, in its order."

	^ self
		  readPart: 0
		  ofType: (ORTElementType code: keyCode)
		  from: anAddress
		  of: aRuntime
]

{ #category : 'private' }
ORTMapType >> readPart: anIndex ofType: anElementType from: anAddress of: aRuntime [
	"Both parts are tensors with one dimension, and their elements have the types that I know."

	^ aRuntime
		  useItemAt: anIndex
		  of: anAddress
		  during: [ :part | anElementType valuesOf: part count: ((ORTTypeReader on: aRuntime) elementCountAt: part) of: aRuntime ]
]

{ #category : 'converting' }
ORTMapType >> readValuesFrom: anAddress of: aRuntime [
	"The same for the values, in the order of the keys."

	^ self
		  readPart: 1
		  ofType: itemType elementType
		  from: anAddress
		  of: aRuntime
]

{ #category : 'converting' }
ORTMapType >> valueFrom: anObject in: aRuntime [

	anObject isDictionary ifFalse: [
			ORTInvalidValueError signal: ('It must be a dictionary for {1}, not {2}.' format: {
						 self description.
						 (anObject printStringLimitedTo: 100) }) ].
	^ ORTMap from: anObject type: self in: aRuntime
]

{ #category : 'converting' }
ORTMapType >> valueOnAddress: anAddress of: aRuntime [

	self checkSupported.
	^ ORTMap new
		  address: anAddress of: aRuntime type: self;
		  yourself
]
