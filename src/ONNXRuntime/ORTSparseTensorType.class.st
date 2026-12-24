"
I describe a sparse tensor. Its shape is the shape it would have if dense. The storage format belongs to each value.

Example:

	ORTSparseTensorType code: 1 shape: #(2 2)
"
Class {
	#name : 'ORTSparseTensorType',
	#superclass : 'ORTTensorType',
	#category : 'ONNXRuntime-Types',
	#package : 'ONNXRuntime',
	#tag : 'Types'
}

{ #category : 'checking' }
ORTSparseTensorType >> check: aValue [

	self checkType: aValue valueType
]

{ #category : 'checking' }
ORTSparseTensorType >> checkType: other [

	(other isSparseTensor and: [ other code = code ]) ifFalse: [ self refuse: other description ].
	(self acceptsShape: other shape) ifFalse: [
			ORTInvalidValueError signal: ('Expected sparse shape {1}, got {2}' format: {
						 shape.
						 other shape }) ]
]

{ #category : 'accessing' }
ORTSparseTensorType >> description [

	^ 'sparse_' , super description
]

{ #category : 'testing' }
ORTSparseTensorType >> isSparseTensor [

	^ true
]

{ #category : 'testing' }
ORTSparseTensorType >> isSupported [

	^ super isSupported and: [ self elementType bits = 0 or: [ self elementType bits >= 8 ] ]
]

{ #category : 'testing' }
ORTSparseTensorType >> isTensor [

	^ false
]

{ #category : 'converting' }
ORTSparseTensorType >> readFrom: anAddress of: aRuntime [

	^ ORTSparseReader new read: anAddress type: self in: aRuntime
]

{ #category : 'converting' }
ORTSparseTensorType >> valueFrom: anObject in: aRuntime [

	(anObject isKindOf: ORTSparseData) ifFalse: [ self refuse: 'a dense or absent value. Supply ORTSparseData' ].
	self checkType: anObject valueType.
	^ anObject asNativeIn: aRuntime
]

{ #category : 'converting' }
ORTSparseTensorType >> valueOn: aHandle [

	^ ORTSparseTensor new
		  take: aHandle type: self;
		  yourself
]
