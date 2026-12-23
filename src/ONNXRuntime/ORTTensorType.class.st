"
I am the type of a dense tensor: the type of its elements, and its shape.

A dimension of my shape is an integer when it is fixed, a string when a model only gives it a name, and nil when nothing is said of it. My shape is nil when none is declared.

Example:

	type := session inputs first valueType.
	type type.         ""#float""
	type shape.        ""#('batch' 3 224 224)""
	type description.  ""'tensor(float)'""

Instance variables:
- code: the number of the element type in the C API
- shape: an array, or nil
"
Class {
	#name : 'ORTTensorType',
	#superclass : 'ORTValueType',
	#instVars : [
		'code',
		'shape'
	],
	#category : 'ONNXRuntime-Types',
	#package : 'ONNXRuntime',
	#tag : 'Types'
}

{ #category : 'instance creation' }
ORTTensorType class >> code: anInteger shape: aShape [

	^ self new
		  code: anInteger shape: aShape;
		  yourself
]

{ #category : 'instance creation' }
ORTTensorType class >> named: aSymbol [
	"The type of the tensors with these elements, of any shape."

	^ self code: (ORTElementType named: aSymbol) code shape: nil
]

{ #category : 'testing' }
ORTTensorType >> acceptsShape: aShape [
	"Whether a tensor of this shape is one of mine. A dimension that only has a name may be of any size, and an unknown shape is a good one."

	(shape isNil or: [ aShape isNil ]) ifTrue: [ ^ true ].
	shape size = aShape size ifFalse: [ ^ false ].
	shape with: aShape do: [ :mine :other | (mine isInteger and: [ other isInteger and: [ mine ~= other ] ]) ifTrue: [ ^ false ] ].
	^ true
]

{ #category : 'checking' }
ORTTensorType >> check: anORTValue [
	"The library itself checks the elements and the shape of a tensor that is no part of another value, and its message is a good one."

	anORTValue valueType isTensor ifFalse: [ self refuse: anORTValue valueType description ]
]

{ #category : 'checking' }
ORTTensorType >> checkType: aValueType [

	(aValueType isTensor and: [ aValueType code = code ]) ifFalse: [ self refuse: aValueType description ].
	(self acceptsShape: aValueType shape) ifFalse: [
			ORTInvalidValueError signal: ('It must have the shape {1}, not {2}.' format: {
						 shape printString.
						 aValueType shape printString }) ]
]

{ #category : 'accessing' }
ORTTensorType >> code [

	^ code
]

{ #category : 'initialization' }
ORTTensorType >> code: anInteger shape: aShape [

	code := anInteger.
	shape := aShape
]

{ #category : 'accessing' }
ORTTensorType >> description [

	^ 'tensor({1})' format: { (ORTElementType nameOfCode: code) }
]

{ #category : 'accessing' }
ORTTensorType >> elementType [
	"The ORTElementType of my elements, or an error when this binding does not know it."

	^ ORTElementType code: code
]

{ #category : 'testing' }
ORTTensorType >> isSupported [

	^ ORTElementType types anySatisfy: [ :each | each code = code ]
]

{ #category : 'testing' }
ORTTensorType >> isTensor [

	^ true
]

{ #category : 'converting' }
ORTTensorType >> nest: aCollection [
	"Elements in row-major order, in arrays of arrays: one level for each dimension of my shape. Without a dimension, the only element."

	^ self nest: aCollection readStream level: 1
]

{ #category : 'private' }
ORTTensorType >> nest: aStream level: aLevel [

	aLevel > shape size ifTrue: [ ^ aStream next ].
	^ (1 to: (shape at: aLevel)) collect: [ :each | self nest: aStream level: aLevel + 1 ] as: Array
]

{ #category : 'converting' }
ORTTensorType >> readFrom: anAddress of: aRuntime [
	"The type that I am may come from a declaration, which does not know the shape of each tensor."

	| type |
	type := (ORTTypeReader on: aRuntime) typeOfValueAt: anAddress.
	^ type nest: (type valuesFrom: anAddress of: aRuntime)
]

{ #category : 'accessing' }
ORTTensorType >> shape [

	^ shape
]

{ #category : 'accessing' }
ORTTensorType >> size [
	"How many elements a tensor of my shape has. All its dimensions are fixed."

	^ shape inject: 1 into: [ :product :each | product * each ]
]

{ #category : 'accessing' }
ORTTensorType >> type [
	"The name of the type of my elements, such as #float."

	^ self elementType name
]

{ #category : 'converting' }
ORTTensorType >> valueFrom: anObject in: aRuntime [

	^ ORTTensor from: anObject type: self elementType name in: aRuntime
]

{ #category : 'converting' }
ORTTensorType >> valueOnAddress: anAddress of: aRuntime [

	^ ORTTensor new
		  address: anAddress of: aRuntime type: self;
		  yourself
]

{ #category : 'converting' }
ORTTensorType >> valuesFrom: anAddress of: aRuntime [
	"A copy of the elements of the native tensor at the address, which has my shape."

	^ self elementType valuesOf: anAddress count: self size of: aRuntime
]

{ #category : 'converting' }
ORTTensorType >> withoutShape [

	^ self class code: code shape: nil
]
