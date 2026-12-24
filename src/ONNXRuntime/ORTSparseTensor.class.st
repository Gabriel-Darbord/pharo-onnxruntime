"
I own a sparse OrtValue. Read my stored entries without allocating the dense matrix. #asPharoValue copies them to ORTSparseData.

Example:

	(ORTSparseData coo: #(2 2) type: #float values: #(3) linear: #(1)) asNative closeAfter: [ :matrix | matrix indices ]
"
Class {
	#name : 'ORTSparseTensor',
	#superclass : 'ORTValue',
	#instVars : [
		'declaration'
	],
	#category : 'ONNXRuntime-Tensors',
	#package : 'ONNXRuntime',
	#tag : 'Tensors'
}

{ #category : 'converting' }
ORTSparseTensor >> asPharoValue [

	^ self withAddress: [ :address :runtime | declaration readFrom: address of: runtime ]
]

{ #category : 'accessing' }
ORTSparseTensor >> blockShape [

	^ self asPharoValue blockShape
]

{ #category : 'accessing' }
ORTSparseTensor >> elementType [

	^ declaration elementType
]

{ #category : 'accessing' }
ORTSparseTensor >> format [

	^ self asPharoValue format
]

{ #category : 'accessing' }
ORTSparseTensor >> indices [

	^ self asPharoValue indices
]

{ #category : 'initialization' }
ORTSparseTensor >> initializeFrom: data in: runtime [

	declaration := data valueType.
	self
		own: [
				runtime addressFrom: [ :out |
						runtime call: 'CreateSparseTensorAsOrtValue' with: {
								runtime allocator.
								((ORTElementType named: #int64) encode: declaration shape).
								declaration shape size.
								declaration code.
								out } ] ]
		of: runtime.
	[ data fill: handle address in: runtime ] ifCurtailed: [ self closeIfOpen ]
]

{ #category : 'private' }
ORTSparseTensor >> kind [

	^ 'sparse tensor'
]

{ #category : 'accessing' }
ORTSparseTensor >> offsets [

	^ self asPharoValue offsets
]

{ #category : 'accessing' }
ORTSparseTensor >> shape [

	^ declaration shape copy
]

{ #category : 'initialization' }
ORTSparseTensor >> take: aHandle type: aType [

	declaration := aType.
	self take: aHandle
]

{ #category : 'accessing' }
ORTSparseTensor >> type [

	^ declaration type
]

{ #category : 'accessing' }
ORTSparseTensor >> valueType [

	^ declaration
]

{ #category : 'accessing' }
ORTSparseTensor >> values [

	^ self asPharoValue values
]
