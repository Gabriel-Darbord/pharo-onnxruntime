"
I check the sequences, the maps and the optional values: what goes in comes out, and what cannot go in is refused with its place.
"
Class {
	#name : 'ORTNestedValueTest',
	#superclass : 'ORTTestCase',
	#category : 'ONNXRuntime-Tests-Values',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Values'
}

{ #category : 'private' }
ORTNestedValueTest >> evaluate: aModel with: aDictionary [

	^ ORTSession onBytes: aModel do: [ :session | session evaluate: aDictionary ]
]

{ #category : 'running' }
ORTNestedValueTest >> setUp [

	super setUp.
	self needLibrary
]

{ #category : 'private' }
ORTNestedValueTest >> should: aBlock refuseWith: aText [

	self
		should: aBlock
		raise: ORTInvalidValueError
		whoseDescriptionIncludes: aText
		description: 'It says what is wrong, and where'
]

{ #category : 'tests - optional values' }
ORTNestedValueTest >> testAbsentAndPresent [

	| results |
	results := self evaluate: ORTTestModels optionals with: {
			           ('pair' -> nil).
			           ('several' -> #( #( 1 ) #( 2 3 ) )) }.
	self assert: (results includesKey: 'samePair').
	self assert: (results at: 'samePair') isNil.
	self deny: (results at: 'hasPair').
	self assert: (results at: 'sameSeveral') equals: #( #( 1.0 ) #( 2.0 3.0 ) ).
	self assert: (results at: 'hasSeveral').
	results := self evaluate: ORTTestModels optionals with: {
			           ('pair' -> #( 1 2 )).
			           ('several' -> nil) }.
	self assert: (results at: 'samePair') equals: #( 1.0 2.0 ).
	self assert: (results at: 'hasPair').
	self assert: (results at: 'sameSeveral') isNil.
	self deny: (results at: 'hasSeveral')
]

{ #category : 'tests - optional values' }
ORTNestedValueTest >> testAbsentIsNotEmpty [
	"An empty sequence is there."

	ORTSession onBytes: ORTTestModels optionals do: [ :session |
			ORTSequence emptyOf: #float do: [ :empty |
					| results |
					results := session run: {
							           ('pair' -> nil).
							           ('several' -> empty) }.
					self assert: (results at: 'samePair') isAbsent.
					self assert: (results at: 'samePair') asPharoValue isNil.
					self assert: (results at: 'samePair') printString equals: 'an ORTAbsentValue(optional(tensor(float)))'.
					self deny: (results at: 'sameSeveral') isAbsent.
					self assert: (results at: 'sameSeveral') asPharoValue equals: #(  ).
					self assert: (results at: 'hasSeveral') asPharoValue.
					"The absent value of a run is absent for the next one too."
					(session
						 run: {
								 ('pair' -> (results at: 'samePair')).
								 ('several' -> (results at: 'sameSeveral')) }
						 outputs: #( 'hasPair' )) do: [ :each |
							self deny: each asPharoValue.
							each close ].
					results do: [ :each | each close ] ] ]
]

{ #category : 'tests - optional values' }
ORTNestedValueTest >> testAbsentOnlyWhereOptional [

	ORTSession onBytes: ORTTestModels sequences do: [ :session |
			self
				should: [ session run: { ('tensors' -> nil) } ]
				refuseWith: 'input tensors: It must be an ORTValue of the type seq(tensor(float)), not nil'.
			self
				should: [ session run: { ('tensors' -> (ORTAbsentValue of: (ORTOptionalType of: session inputs first valueType))) } ]
				refuseWith: 'input tensors: It must be seq(tensor(float)), not optional(seq(tensor(float)))'.
			self should: [ session evaluate: { ('tensors' -> nil) } ] refuseWith: 'input tensors: ' ].
	ORTSession
		onBytes: ORTTestModels defaultInput
		do: [ :session | "The default value stands for an input that is left out, not for nil."
				self
					should: [
							session evaluate: {
									('x' -> #( 1 2 )).
									('offset' -> nil) } ]
					refuseWith: 'input offset: nil does not fit' ]
]

{ #category : 'tests - optional values' }
ORTNestedValueTest >> testAbsentSequenceWithItemShapes [

	ORTSession onBytes: ORTTestModels sequenceOfPairs do: [ :session |
			session binding closeAfter: [ :io |
					| absent inputs message ledger |
					absent := ORTAbsentValue of: session inputs first valueType.
					inputs := { ('pairs' -> absent) }.
					message := 'input pairs: It must be seq(tensor(float)), not an absent value'.
					ledger := ORTLedgerTable
						          watch: [
								          self should: [ session run: inputs ] refuseWith: message.
								          self should: [ session runAsync: inputs ] refuseWith: message.
								          self should: [ io bindInput: 'pairs' to: absent ] refuseWith: message ]
						          failingAt: 1.
					self deny: ledger callFailed ] ]
]

{ #category : 'tests - sequences' }
ORTNestedValueTest >> testAtAndDo [

	| last |
	ORTSequence from: #( #( 1 2 ) #( 3 ) ) type: #float do: [ :sequence |
			| seen |
			self assert: sequence size equals: 2.
			self deny: sequence isEmpty.
			seen := OrderedCollection new.
			sequence do: [ :each |
					seen add: each values.
					last := each ].
			self assert: seen asArray equals: #( #( 1.0 2.0 ) #( 3.0 ) ).
			self assert: last isClosed.
			last := sequence at: 1.
			#( 0 3 nil 1.0 ) do: [ :index | self should: [ sequence at: index ] raise: SubscriptOutOfBounds ] ].
	self assert: last values equals: #( 1.0 2.0 ).
	last close
]

{ #category : 'tests - sequences' }
ORTNestedValueTest >> testEmptySequence [
	"The library cannot make one. A model can, and the library takes it."

	ORTSession onBytes: ORTTestModels sequences do: [ :session |
			{
				[ session evaluate: { ('tensors' -> #(  )) } ].
				[ ORTSequence from: #(  ) type: #float ].
				[ ORTSequence withAll: #(  ) ] } do: [ :use |
					self
						should: use
						raise: ORTEmptySequenceError
						whoseDescriptionIncludes: 'emptyOf:'
						description: 'It says what does it' ].
			ORTSequence emptyOf: #float do: [ :empty |
					| results |
					self assertEmpty: empty.
					self assert: empty itemShapes equals: #(  ).
					self assert: empty asPharoValue equals: #(  ).
					results := session run: { ('tensors' -> empty) }.
					self assert: (results at: 'length') asPharoValue equals: 0.
					self assert: (results at: 'same') asPharoValue equals: #(  ).
					results do: [ :each | each close ] ].
			ORTSequence emptyOf: #int64 do: [ :empty |
				self should: [ session run: { ('tensors' -> empty) } ] refuseWith: 'It must be seq(tensor(float)), not seq(tensor(int64))' ] ]
]

{ #category : 'tests - sequences' }
ORTNestedValueTest >> testEmptySequenceIsNoEmptyTensor [

	| results |
	results := self evaluate: ORTTestModels emptySequences with: #(  ).
	self assert: (results at: 'nothing') equals: #(  ).
	self assert: (results at: 'emptyTensor') equals: #( #(  ) ).
	ORTSession onBytes: ORTTestModels emptySequences do: [ :session |
			| values |
			values := session run: #(  ).
			self assert: (values at: 'nothing') itemShapes equals: #(  ).
			self assert: (values at: 'emptyTensor') itemShapes equals: #( #( 0 3 ) ).
			values do: [ :each | each close ] ].
	results := self evaluate: ORTTestModels sequences with: { ('tensors' -> #( #(  ) )) }.
	self assert: (results at: 'length') equals: 1.
	self assert: (results at: 'same') equals: #( #(  ) )
]

{ #category : 'tests - sequences' }
ORTNestedValueTest >> testEmptySequenceOfEachType [
	"The model is made of bytes, with the number of the type inside. The library knows no empty sequence of the other types."

	| types |
	types := #( #float #double #float16 #int8 #uint8 #int16 #uint16 #int32 #uint32 #int64 #uint64 #bool #string ).
	types do: [ :type |
			ORTSequence emptyOf: type do: [ :empty |
					self assertEmpty: empty.
					self assert: empty valueType itemType type equals: type ] ].
	self should: [ ORTSequence emptyOf: #uint4 ] raise: ORTStatusError.
	self should: [ ORTSequence emptyOf: #complex ] raise: ORTUnsupportedTypeError
]

{ #category : 'tests - errors' }
ORTNestedValueTest >> testErrorsSayWhere [

	| maps |
	ORTSession onBytes: ORTTestModels sequences do: [ :session |
			self
				should: [ session evaluate: { ('tensors' -> #( #( 1 2 ) #( 3 #three ) )) } ]
				refuseWith: 'input tensors[2]: #three does not fit in the element type float'.
			self
				should: [ session evaluate: { ('tensors' -> #( #( #( 1 2 ) #( 3 ) ) )) } ]
				refuseWith: 'input tensors[1]: The arrays of a tensor'.
			self should: [ session evaluate: { ('tensors' -> 3) } ] refuseWith: 'input tensors: It must be an array'.
			ORTTensor from: #( 1 2 ) type: #float do: [ :tensor |
					self
						should: [ session run: { ('tensors' -> tensor) } ]
						refuseWith: 'input tensors: It must be seq(tensor(float)), not tensor(float)' ].
			self should: [ session run: { ('tensors' -> #( #( 1 2 ) )) } ] refuseWith: 'evaluate:'.
			self should: [ session evaluate: #(  ) ] refuseWith: 'also needs these inputs: tensors' ].
	ORTSession onBytes: ORTTestModels sequenceOfPairs do: [ :session |
			self
				should: [ session evaluate: { ('pairs' -> #( #( #( 1 2 ) ) #( #( 3 4 5 ) ) )) } ]
				refuseWith: 'input pairs[2]: It must have the shape #(''rows'' 2), not #(1 3)' ].
	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			self
				should: [
						session evaluate: {
								('a' -> #( #( 1 2 ) )).
								('b' -> #( #( 1 #two ) )) } ]
				refuseWith: 'input b: #two does not fit' ].
	maps := ORTSequenceType of: (ORTMapType from: #string to: #float).
	[
		maps
			valueFrom: {
					{ ('cat' -> 1) } asDictionary.
					{
						('dog' -> 2).
						('cat' -> 'three') } asDictionary }
			in: ORTRuntime current.
		self fail ]
		on: ORTInvalidValueError
		do: [ :error |
				self assert: error location equals: '[2][''cat'']'.
				self assert: (error messageText beginsWith: '[2][''cat'']: ''three'' does not fit') ]
]

{ #category : 'tests - maps' }
ORTNestedValueTest >> testMapValues [

	| dictionary |
	dictionary := {
		              ('b' -> 1.5).
		              ('a' -> 2.5) } asDictionary.
	ORTMap
		from: dictionary
		keyType: #string
		valueType: #double
		do: [ :map |
				self assert: map size equals: 2.
				self assert: map keys equals: #( 'a' 'b' ).
				self assert: map values equals: #( 2.5 1.5 ).
				self assert: map asPharoValue equals: dictionary.
				self assert: map printString equals: 'an ORTMap(map(string,tensor(double)))' ].
	ORTMap
		from: Dictionary new
		keyType: #int64
		valueType: #string
		do: [ :map |
				self assertEmpty: map keys.
				self assert: map asPharoValue equals: Dictionary new ]
]

{ #category : 'tests - maps' }
ORTNestedValueTest >> testMaps [
	"Every map that the library has. A key that is not in the map gives a zero, or an empty string."

	| results |
	results := self evaluate: ORTTestModels dictionaries with: {
			           ('stringToInt64' -> {
				            ('b' -> (2 ** 62)).
				            ('été' -> -1) } asDictionary).
			           ('stringToFloat' -> { ('été' -> 0.5) } asDictionary).
			           ('stringToDouble' -> { ('b' -> 0.1) } asDictionary).
			           ('int64ToString' -> {
				            (2 ** 53 + 1 -> 'été').
				            (-4 -> '冬') } asDictionary).
			           ('int64ToFloat' -> {
				            (2 ** 53 + 1 -> 0.5).
				            (2 ** 53 -> 9) } asDictionary).
			           ('int64ToDouble' -> { (-4 -> 0.1) } asDictionary) }.
	self assert: (results at: 'stringToInt64Row') equals: { {
			(2 ** 62).
			-1.
			0 } }.
	self assert: (results at: 'stringToFloatRow') equals: #( #( 0.0 0.5 0.0 ) ).
	self assert: (results at: 'stringToDoubleRow') equals: #( #( 0.1 0.0 0.0 ) ).
	self assert: (results at: 'int64ToStringRow') equals: #( #( 'été' '冬' '' ) ).
	self assert: (results at: 'int64ToFloatRow') equals: #( #( 0.5 0.0 0.0 ) ).
	self assert: (results at: 'int64ToDoubleRow') equals: #( #( 0.0 0.1 0.0 ) )
]

{ #category : 'tests - maps' }
ORTNestedValueTest >> testMapsThatAreRefused [

	self
		should: [ ORTMap from: { (1.5 -> 1) } asDictionary keyType: #int64 valueType: #float ]
		refuseWith: '[1.5]: 1.5 does not fit in the element type int64'.
	self
		should: [ ORTMap from: { ('a' -> 1) } asDictionary keyType: #int64 valueType: #float ]
		refuseWith: '[''a'']: ''a'' does not fit in the element type int64'.
	self
		should: [ ORTMap from: { ('a' -> #( 1 )) } asDictionary keyType: #string valueType: #float ]
		refuseWith: '[''a'']: #(1) does not fit in the element type float'.
	self should: [ ORTMap from: #( 1 2 ) keyType: #string valueType: #float ] refuseWith: 'It must be a dictionary'.
	"The library would keep one of them, and say nothing."
	self
		should: [ ORTMap from: (IdentityDictionary with: 'a' copy -> 1 with: 'a' copy -> 2) keyType: #string valueType: #float ]
		refuseWith: 'cannot have the key ''a'' twice'.
	#( #( #int32 #float ) #( #string #int32 ) #( #float #float ) ) do: [ :types |
		self should: [ ORTMap from: Dictionary new keyType: types first valueType: types second ] raise: ORTUnsupportedTypeError ]
]

{ #category : 'tests - sequences' }
ORTNestedValueTest >> testMembersOfDifferentKinds [

	| tensor other map |
	tensor := ORTTensor from: 1 type: #float.
	other := ORTTensor from: 1 type: #double.
	map := ORTMap from: { (1 -> 1) } asDictionary keyType: #int64 valueType: #float.
	ORTSequence
		withAll: {
				tensor.
				tensor }
		do: [ :sequence |
				self assert: sequence asPharoValue equals: #( 1.0 1.0 ).
				self
					should: [
							ORTSequence withAll: {
									tensor.
									sequence } ]
					refuseWith: '[2]: A sequence holds ORTTensors or ORTMaps' ].
	self
		should: [
				ORTSequence withAll: {
						tensor.
						other } ]
		refuseWith: '[2]: It must be tensor(float), not tensor(double)'.
	self
		should: [
				ORTSequence withAll: {
						map.
						tensor } ]
		refuseWith: '[2]: It must be map(int64,tensor(float)), not tensor(float)'.
	self should: [ ORTSequence withAll: { 3 } ] refuseWith: '[1]: A sequence holds'.
	self should: [ ORTSequence withAll: tensor ] refuseWith: 'must be in an array'.
	ORTSequence withAll: { map } do: [ :sequence | self assert: sequence asPharoValue equals: { { (1 -> 1.0) } asDictionary } ].
	{
		tensor.
		other.
		map } do: [ :each | each close ]
]

{ #category : 'tests - errors' }
ORTNestedValueTest >> testNumberOfDimensionsOfEachTensor [
	"A named dimension may be of any size, but it is there."

	ORTSession onBytes: ORTTestModels sequencesOfTablesAndNumbers do: [ :session |
			self assert: (session inputs collect: [ :each | each valueType itemType shape ]) equals: #( #( 'rows' 'columns' )
			   #(  ) ).
			self
				assert: (session evaluate: {
							 ('tables' -> #( #( #( 1 2 ) ) #( #( 3 ) #( 4 ) ) )).
							 ('numbers' -> #( 5 6 )) }) asDictionary
				equals: {
						('sameTables' -> #( #( #( 1.0 2.0 ) ) #( #( 3.0 ) #( 4.0 ) ) )).
						('sameNumbers' -> #( 5.0 6.0 )) } asDictionary.
			self
				should: [
						session evaluate: {
								('tables' -> #( #( #( 1 2 ) ) #( 1 2 ) )).
								('numbers' -> #( 5 )) } ]
				refuseWith: 'input tables[2]: It must have the shape #(''rows'' ''columns''), not #(2)'.
			self
				should: [
						session evaluate: {
								('tables' -> #( #( #( 1 2 ) ) )).
								('numbers' -> #( #( 1 2 ) )) } ]
				refuseWith: 'input numbers[1]: It must have the shape #(), not #(2)' ]
]

{ #category : 'tests - optional values' }
ORTNestedValueTest >> testOmittedIsNotAbsent [

	ORTSession onBytes: ORTTestModels optionals do: [ :session |
			self
				should: [ session evaluate: { ('pair' -> #( 1 2 )) } ]
				refuseWith: 'also needs these inputs: several. Give nil for an optional value that is absent'.
			self should: [ session run: { ('several' -> nil) } ] refuseWith: 'also needs these inputs: pair' ]
]

{ #category : 'tests - optional values' }
ORTNestedValueTest >> testOptionalOfAnotherType [

	ORTSession onBytes: ORTTestModels optionals do: [ :session |
			self
				should: [
						session evaluate: {
								('pair' -> #( 1 2 3 )).
								('several' -> nil) } ]
				refuseWith: 'input pair: It must have the shape #(2), not #(3)'.
			ORTTensor from: #( 1 2 ) type: #double do: [ :tensor |
					self
						should: [
								session run: {
										('pair' -> tensor).
										('several' -> nil) } ]
						refuseWith: 'input pair: It must be tensor(float), not tensor(double)'.
					self
						should: [
								session run: {
										('pair' -> nil).
										('several' -> tensor) } ]
						refuseWith: 'input several: It must be seq(tensor(float)), not tensor(double)' ] ]
]

{ #category : 'tests - maps' }
ORTNestedValueTest >> testScoresByClass [
	"What ZipMap makes: a map for each row. A double has no 2 ** 53 + 1."

	| results |
	results := self evaluate: ORTTestModels scoresByClass with: { ('scores' -> #( #( 0.25 0.75 ) #( 1 0 ) )) }.
	self assert: results keys asArray equals: #( 'same' 'byNumber' 'byName' ).
	self assert: (results at: 'same') equals: #( #( 0.25 0.75 ) #( 1.0 0.0 ) ).
	self assert: (results at: 'byNumber') equals: {
			{
				(2 ** 53 + 1 -> 0.25).
				(-4 -> 0.75) } asDictionary.
			{
				(2 ** 53 + 1 -> 1.0).
				(-4 -> 0.0) } asDictionary }.
	self assert: (results at: 'byName') equals: {
			{
				('été' -> 0.25).
				('冬' -> 0.75) } asDictionary.
			{
				('été' -> 1.0).
				('冬' -> 0.0) } asDictionary }
]

{ #category : 'tests - maps' }
ORTNestedValueTest >> testScoresOfNoRow [

	ORTSession onBytes: ORTTestModels scoresByClass do: [ :session |
			ORTTensor
				fromArray: #(  )
				shape: #( 0 2 )
				type: #float
				do: [ :scores |
						| results |
						results := session run: { ('scores' -> scores) } outputs: #( 'byName' 'same' ).
						self assert: (results at: 'byName') asPharoValue equals: #(  ).
						self assert: (results at: 'byName') valueType itemType keyType equals: #string.
						self assert: (results at: 'same') shape equals: #( 0 2 ).
						results do: [ :each | each close ] ] ]
]

{ #category : 'tests - sequences' }
ORTNestedValueTest >> testSelectedOutputs [
	"Each kind of output, alone and beside the others."

	ORTSession onBytes: ORTTestModels otherOutputs do: [ :session |
			| input all |
			input := { ('x' -> #( #( 1 2 ) )) }.
			all := session evaluate: input.
			self assert: all equals: (OrderedDictionary newFromPairs: {
						 'dense'.
						 #( #( 1.0 2.0 ) ).
						 'sequence'.
						 #( #( #( 1.0 2.0 ) ) #( #( 1.0 2.0 ) ) ).
						 'maps'.
						 { {
							 (0 -> 1.0).
							 (1 -> 2.0) } asDictionary }.
						 'optional'.
						 #( #( 1.0 2.0 ) ) }).
			all keysAndValuesDo: [ :name :value | self assert: ((session evaluate: input outputs: { name }) at: name) equals: value ].
			self assert: (session evaluate: input outputs: #( 'maps' 'dense' )) keys asArray equals: #( 'maps' 'dense' ) ]
]

{ #category : 'tests - maps' }
ORTNestedValueTest >> testSequenceOfOtherMaps [
	"The library has no such sequence. The binding says it before the call."

	#( #string #int64 ) do: [ :key |
			self assert: (ORTSequenceType of: (ORTMapType from: key to: #float)) isSupported.
			#( #string #int64 #double ) do: [ :value |
					ORTMap
						from: Dictionary new
						keyType: key
						valueType: value
						do: [ :map |
								self
									should: [ ORTSequence withAll: { map } ]
									raise: ORTUnsupportedTypeError
									whoseDescriptionIncludes: map valueType description
									description: 'It names the type' ] ] ]
]

{ #category : 'tests - sequences' }
ORTNestedValueTest >> testStrings [

	self
		assert:
		((self evaluate: ORTTestModels sequenceOfStrings with: { ('texts' -> #( #( 'a' '' ) #( #( 'été' '冬' ) ) )) }) at: 'same')
		equals: #( #( 'a' '' ) #( #( 'été' '冬' ) ) )
]

{ #category : 'tests - errors' }
ORTNestedValueTest >> testStringsThatAreNotInUTF8 [
	"The model holds them, and nothing refuses them before the run. The error says where they are."

	{
		('names' -> 'output names: The string 2 is not in UTF-8: #[255].').
		('several' -> 'output several[1]: The string 2 is not in UTF-8: #[255].').
		('byName' -> 'output byName[1]: The string 2 is not in UTF-8: #[195].') } do: [ :each |
			self
				should: [
						ORTSession
							onBytes: ORTTestModels brokenStrings
							do: [ :session | session evaluate: { ('scores' -> #( #( 1 2 ) )) } outputs: { each key } ] ]
				raise: ORTInvalidStringError
				withExceptionDo: [ :error | self assert: error messageText equals: each value ] ]
]

{ #category : 'tests - maps' }
ORTNestedValueTest >> testStringsWithAByteOrderMark [
	"The character that can mark the byte order of a file is one of the characters of a name, a label or an element. Python answers the same."

	| mark texts labels |
	mark := (Character codePoint: 16rFEFF) asString.
	texts := {
		         ('b' , mark).
		         ('a' , mark , 'b').
		         mark.
		         (mark , mark , 'a') }.
	labels := {
		          (mark , 'setosa' -> 1.0).
		          ('setosa' -> 2.0).
		          ('setosa' , mark -> 3.0) } asDictionary.
	ORTSession onBytes: ORTTestModels markedStrings do: [ :session |
			| results |
			self assert: session inputs first name equals: mark , 'texts'.
			self assert: session inputs first shape equals: { (mark , 'count') }.
			results := session evaluate: {
					           (mark , 'texts' -> texts).
					           ('scores' -> #( #( 1 2 3 ) )) }.
			self assert: (results at: 'same' , mark) equals: texts.
			self assert: (results at: 'byName') equals: { labels } ].
	ORTMap
		from: labels
		keyType: #string
		valueType: #float
		do: [ :map |
				self assert: map size equals: 3.
				self assert: map asPharoValue equals: labels ]
]

{ #category : 'tests - sequences' }
ORTNestedValueTest >> testTensorsOfDifferentShapes [
	"Arrays of the same size stay several tensors."

	| results |
	#( #( #( 1.0 2.0 ) #( 3.0 ) ) #( #( 1.0 2.0 ) #( 3.0 4.0 ) ) #( 1.0 #( 2.0 ) #( #( 3.0 ) ) ) ) do: [ :arrays |
			results := self evaluate: ORTTestModels sequences with: { ('tensors' -> arrays) }.
			self assert: (results at: 'length') equals: arrays size.
			self assert: (results at: 'same') equals: arrays ].
	ORTSequence from: #( #( 1 2 ) #( 3 4 ) ) type: #int64 do: [ :sequence |
			self assert: sequence itemShapes equals: #( #( 2 ) #( 2 ) ).
			self assert: sequence printString equals: 'an ORTSequence(seq(tensor(int64)) 2)' ]
]

{ #category : 'tests' }
ORTNestedValueTest >> testTheApiItselfRefusesToMakeAnEmptySequence [
	"When this fails with a new release, #evaluate: can take an empty sequence, and ORTEmptySequenceError can go."

	| lines |
	lines := self
		         linesOf: (self needRepositoryFile: 'scripts/empty_sequence.c') contents
		         arguments: { self needLibrary library file fullName }.
	self assertCollection: lines includesAll: #( 'CreateValue with 0 members: 1 Number of values should be at least 1.'
		   'CreateValue with 1 member: 0 OK' )
]

{ #category : 'tests - optional values' }
ORTNestedValueTest >> testUntypedAbsenceForOptionalInput [

	ORTSession onBytes: ORTTestModels optionals do: [ :session |
			| absent inputs |
			absent := ORTAbsentValue new.
			inputs := {
				          ('pair' -> absent).
				          ('several' -> nil) }.
			((session run: inputs outputs: #( 'hasPair' )) at: 'hasPair') closeAfter: [ :value | self deny: value asPharoValue ].
			((session runAsync: inputs outputs: #( 'hasPair' )) wait at: 'hasPair') closeAfter: [ :value | self deny: value asPharoValue ].
			session binding closeAfter: [ :io |
					io
						bindInput: 'pair' to: absent;
						bindInput: 'several' to: nil;
						bindOutput: 'hasPair'.
					self deny: (io evaluate at: 'hasPair') ] ]
]

{ #category : 'tests - optional values' }
ORTNestedValueTest >> testUntypedAbsenceForRequiredSparseInput [

	ORTSession onBytes: ORTFeatureScores model do: [ :session |
			ORTTensor from: #( #( 1 ) #( 2 ) ) type: #float do: [ :weights |
					session binding closeAfter: [ :io |
							| absent inputs message ledger |
							absent := ORTAbsentValue new.
							inputs := {
								          ('A' -> absent).
								          ('B' -> weights) }.
							message := 'input A: It must be sparse_tensor(float), not an absent value'.
							ledger := ORTLedgerTable
								          watch: [
										          self should: [ session run: inputs ] refuseWith: message.
										          self should: [ session runAsync: inputs ] refuseWith: message.
										          self should: [ io bindInput: 'A' to: absent ] refuseWith: message ]
								          failingAt: 1.
							self deny: ledger callFailed ] ] ]
]
