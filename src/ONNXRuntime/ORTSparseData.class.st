"
I hold a sparse matrix entirely in Pharo. My values and indices are flat, in storage order. I can travel through #evaluate: or make a native value for #run:.

Example:

	(ORTSparseData coo: #(2 2) type: #float values: #(3) pairs: #(0 1)) asNative close
"
Class {
	#name : 'ORTSparseData',
	#superclass : 'Object',
	#instVars : [
		'shape',
		'type',
		'values',
		'format',
		'indices',
		'offsets',
		'blockShape'
	],
	#category : 'ONNXRuntime-Tensors',
	#package : 'ONNXRuntime',
	#tag : 'Tensors'
}

{ #category : 'instance creation' }
ORTSparseData class >> blocks: shape type: type values: values blockShape: blockShape indices: indices [

	^ self new
		  shape: shape type: type values: values;
		  blockShape: blockShape;
		  format: #block indices: indices;
		  yourself
]

{ #category : 'instance creation' }
ORTSparseData class >> coo: shape type: type values: values linear: indices [

	^ self new
		  shape: shape type: type values: values;
		  format: #linear indices: indices;
		  yourself
]

{ #category : 'instance creation' }
ORTSparseData class >> coo: shape type: type values: values pairs: indices [

	^ self new
		  shape: shape type: type values: values;
		  format: #pairs indices: indices;
		  yourself
]

{ #category : 'instance creation' }
ORTSparseData class >> csr: shape type: type values: values columns: indices offsets: offsets [

	^ self new
		  shape: shape type: type values: values;
		  offsets: offsets;
		  format: #csr indices: indices;
		  yourself
]

{ #category : 'private' }
ORTSparseData >> array: anObject named: aName [

	(ORTTensor isNested: anObject) ifFalse: [ ORTInvalidTensorError signal: aName , ' must be a flat array' ].
	^ Array withAll: anObject
]

{ #category : 'converting' }
ORTSparseData >> asNative [

	^ self asNativeIn: ORTRuntime current
]

{ #category : 'converting' }
ORTSparseData >> asNativeIn: aRuntime [

	self validate.
	^ ORTSparseTensor new
		  initializeFrom: self in: aRuntime;
		  yourself
]

{ #category : 'accessing' }
ORTSparseData >> blockShape [

	^ blockShape copy
]

{ #category : 'initialization' }
ORTSparseData >> blockShape: anArray [

	blockShape := self array: anArray named: 'block shape'
]

{ #category : 'private' }
ORTSparseData >> checkLength: anArray expected: count named: name [

	anArray size = count ifFalse: [
			ORTInvalidTensorError signal: ('{1} needs {2} entries, got {3}' format: {
						 name.
						 count.
						 anArray size }) ]
]

{ #category : 'private' }
ORTSparseData >> encoded: entries width: aType [

	^ entries ifEmpty: [ nil ] ifNotEmpty: [ (ORTElementType named: aType) encode: entries ]
]

{ #category : 'private' }
ORTSparseData >> encodedValues [

	^ [ type encode: values ]
		  on: ORTInvalidTensorError
		  do: [ :failure |
				  values withIndexDo: [ :each :index |
						  [ type check: each ]
							  on: ORTInvalidTensorError
							  do: [ :error |
									  ORTInvalidTensorError signal: ('values[{1}] {2}' format: {
												   index.
												   error messageText }) ] ].
				  failure pass ]
]

{ #category : 'private' }
ORTSparseData >> fill: address data: data in: runtime [

	| args dims |
	dims := self valuesShape.
	args := {
		        address.
		        runtime cpuMemoryInfo.
		        (self encoded: dims width: #int64).
		        dims size.
		        data }.
	format = #block ifTrue: [
			^ runtime call: 'FillSparseTensorBlockSparse' with: args , {
					  (self encoded: self indicesShape width: #int64).
					  self indicesShape size.
					  (self encoded: indices width: #int32) } ].
	args := args , {
		        (self encoded: indices width: #int64).
		        indices size }.
	format = #csr ifTrue: [
			^ runtime call: 'FillSparseTensorCsr' with: args , {
					  (self encoded: offsets width: #int64).
					  offsets size } ].
	runtime call: 'FillSparseTensorCoo' with: args
]

{ #category : 'private' }
ORTSparseData >> fill: address in: runtime [

	| data |
	data := self encodedValues.
	values ifEmpty: [ ^ self fill: address data: nil in: runtime ].
	type name = #string ifTrue: [ ^ runtime withCStrings: data do: [ :pointers | self fill: address data: pointers in: runtime ] ].
	self fill: address data: data in: runtime
]

{ #category : 'accessing' }
ORTSparseData >> format [

	^ format
]

{ #category : 'initialization' }
ORTSparseData >> format: aSymbol indices: anArray [

	format := aSymbol.
	indices := self array: anArray named: 'indices'.
	self validate.
	self encodedValues
]

{ #category : 'private' }
ORTSparseData >> index: i below: limit [

	| coordinate |
	coordinate := indices at: i.
	(coordinate isInteger and: [ coordinate between: 0 and: limit - 1 ]) ifFalse: [ self invalid: 'indices' at: i ].
	^ coordinate
]

{ #category : 'accessing' }
ORTSparseData >> indices [

	^ indices copy
]

{ #category : 'accessing' }
ORTSparseData >> indicesShape [

	format = #pairs ifTrue: [
			^ {
				  values size.
				  2 } ].
	(format = #block and: [ indices isNotEmpty ]) ifTrue: [
			^ {
				  2.
				  (indices size // 2) } ].
	^ { indices size }
]

{ #category : 'private' }
ORTSparseData >> invalid: aName at: i [

	ORTInvalidTensorError signal: ('{1}[{2}] is out of range, repeated or out of order' format: {
				 aName.
				 i })
]

{ #category : 'accessing' }
ORTSparseData >> offsets [

	^ offsets copy
]

{ #category : 'initialization' }
ORTSparseData >> offsets: anArray [

	offsets := self array: anArray named: 'offsets'
]

{ #category : 'accessing' }
ORTSparseData >> shape [

	^ shape copy
]

{ #category : 'initialization' }
ORTSparseData >> shape: dimensions type: aName values: elements [

	shape := self array: dimensions named: 'shape'.
	type := ORTElementType named: aName.
	(type bits between: 1 and: 7) ifTrue: [
		ORTUnsupportedTypeError signal: 'Sparse storage needs a whole number of bytes per element' ].
	values := self array: elements named: 'values'.
	aName = #string ifTrue: [
			values := values collect: [ :each |
					          each isString
						          ifTrue: [ each copy ]
						          ifFalse: [ each ] ] ].
	self validateShape
]

{ #category : 'accessing' }
ORTSparseData >> type [

	^ type name
]

{ #category : 'checking' }
ORTSparseData >> validate [

	self validateShape.
	format = #csr ifTrue: [ ^ self validateRows ].
	format = #block ifTrue: [ ^ self validateBlocks ].
	format = #pairs ifTrue: [ ^ self validatePairs: values size rows: shape first columns: shape last ].
	format = #linear ifFalse: [ ORTInvalidTensorError signal: 'Unknown sparse format' ].
	self checkLength: indices expected: values size named: 'indices'.
	self validateIncreasingFrom: 1 to: indices size below: shape first * shape last
]

{ #category : 'checking' }
ORTSparseData >> validateBlocks [

	| area |
	values ifEmpty: [
			self checkLength: blockShape expected: 0 named: 'empty block shape'.
			^ self checkLength: indices expected: 0 named: 'indices' ].
	self checkLength: blockShape expected: 2 named: 'block shape'.
	area := ORTTensor countIn: blockShape.
	(area > 0 and: [ area * (indices size // 2) = values size ]) ifFalse: [
		ORTInvalidTensorError signal: 'Block sizes do not match the stored values' ].
	shape with: blockShape do: [ :dimension :width |
		dimension \\ width = 0 ifFalse: [ ORTInvalidTensorError signal: 'Blocks must divide the matrix dimensions' ] ].
	self validatePairs: values size // area rows: shape first // blockShape first columns: shape last // blockShape last
]

{ #category : 'checking' }
ORTSparseData >> validateIncreasingFrom: start to: stop below: limit [

	| previous |
	previous := -1.
	start to: stop do: [ :i |
			| current |
			current := self index: i below: limit.
			current <= previous ifTrue: [ self invalid: 'indices' at: i ].
			previous := current ]
]

{ #category : 'checking' }
ORTSparseData >> validateOffsets [

	| previous |
	previous := 0.
	offsets withIndexDo: [ :offset :i |
			(offset isInteger and: [ offset between: previous and: values size ]) ifFalse: [ self invalid: 'offsets' at: i ].
			(i = 1 and: [ offset ~= 0 ]) ifTrue: [ self invalid: 'offsets' at: i ].
			self validateIncreasingFrom: previous + 1 to: offset below: shape last.
			previous := offset ].
	previous = values size ifFalse: [ self invalid: 'offsets' at: offsets size ]
]

{ #category : 'checking' }
ORTSparseData >> validatePairs: count rows: rows columns: columns [

	| previous |
	self checkLength: indices expected: count * 2 named: 'indices'.
	previous := -1.
	1 to: count do: [ :i |
			| r c position rowIndex columnIndex |
			rowIndex := format = #block
				            ifTrue: [ i ]
				            ifFalse: [ i * 2 - 1 ].
			columnIndex := format = #block
				               ifTrue: [ i + count ]
				               ifFalse: [ i * 2 ].
			r := self index: rowIndex below: rows.
			c := self index: columnIndex below: columns.
			position := r * columns + c.
			position <= previous ifTrue: [ self invalid: 'coordinate' at: i ].
			previous := position ].
	format = #block ifTrue: [ (ORTElementType named: #int32) encode: indices ]
]

{ #category : 'checking' }
ORTSparseData >> validateRows [

	shape first = 16r7FFFFFFFFFFFFFFF ifTrue: [ ORTInvalidTensorError signal: 'Row count plus one exceeds int64' ].
	self checkLength: indices expected: values size named: 'columns'.
	self checkLength: offsets expected: (values ifEmpty: [ 0 ] ifNotEmpty: [ shape first + 1 ]) named: 'offsets'.
	offsets ifNotEmpty: [ self validateOffsets ]
]

{ #category : 'checking' }
ORTSparseData >> validateShape [

	self checkLength: shape expected: 2 named: 'shape'.
	(ORTTensor countIn: shape) > 16r7FFFFFFFFFFFFFFF ifTrue: [ ORTInvalidTensorError signal: 'Matrix size exceeds int64' ]
]

{ #category : 'accessing' }
ORTSparseData >> valueType [

	^ ORTSparseTensorType code: type code shape: self shape
]

{ #category : 'accessing' }
ORTSparseData >> values [

	^ values collect: [ :each | each copy ]
]

{ #category : 'accessing' }
ORTSparseData >> valuesShape [

	(format = #block and: [ values isNotEmpty ]) ifTrue: [ ^ blockShape copyWith: indices size // 2 ].
	^ { values size }
]
