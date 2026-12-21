import 'dart:async';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:build/build.dart';

/// Escapes a string so it is safe inside a single-quoted Dart literal.
String escapeDartString(String value) {
  return value
      .replaceAll(r'\', r'\\')
      .replaceAll("'", r"\'")
      .replaceAll(r'$', r'\$');
}

Future<void> getColumnFromSchema(
  FieldElement? schemaField,
  BuildStep buildStep,
  List<ColumnInfo> columnsData,
) async {
  if (schemaField != null && schemaField.isStatic) {
    final astNode = await buildStep.resolver.astNodeFor(
      schemaField.firstFragment,
      resolve: true,
    );

    if (astNode is VariableDeclaration) {
      final initializer = astNode.initializer;

      if (initializer is RecordLiteral) {
        for (var field in initializer.fields) {
          if (field is RecordLiteralNamedField) {
            final propertyName = field.name.lexeme;
            final expression = field.fieldExpression;

            if (expression is InstanceCreationExpression) {
              final staticType = expression.staticType;
              final typeName = staticType?.element?.name;
              final args = expression.argumentList.arguments;

              String? dbName;
              if (args.isNotEmpty && args.first is SimpleStringLiteral) {
                dbName = (args.first as SimpleStringLiteral).value;
              }

              // Apply default column names if not provided
              if (dbName == null) {
                switch (typeName) {
                  case 'IdColumn':
                    dbName = 'id';
                    break;
                  case 'CreatedAtColumn':
                    dbName = 'created_at';
                    break;
                  case 'UpdatedAtColumn':
                    dbName = 'updated_at';
                    break;
                  case 'DeletedAtColumn':
                    dbName = 'deleted_at';
                    break;
                }
              }

              // Initialize per-column-type defaults BEFORE reading explicit arguments
              bool isNullable =
                  typeName == 'CreatedAtColumn' ||
                  typeName == 'UpdatedAtColumn' ||
                  typeName == 'DeletedAtColumn';
              bool isGuarded =
                  typeName == 'IdColumn' ||
                  typeName == 'CreatedAtColumn' ||
                  typeName == 'UpdatedAtColumn' ||
                  typeName == 'DeletedAtColumn';

              // Positional bool overrides for IdColumn / CreatedAtColumn / UpdatedAtColumn / DeletedAtColumn:
              // Constructor signature is ([String? name, bool isNullable, bool isGuarded])
              final positionalArgs = args
                  .where((a) => a is! NamedArgument)
                  .toList();
              if (positionalArgs.length >= 2 &&
                  positionalArgs[1] is BooleanLiteral) {
                isNullable = (positionalArgs[1] as BooleanLiteral).value;
              }
              if (positionalArgs.length >= 3 &&
                  positionalArgs[2] is BooleanLiteral) {
                isGuarded = (positionalArgs[2] as BooleanLiteral).value;
              }

              for (var arg in args) {
                if (arg is NamedArgument) {
                  final argName = arg.name.lexeme;
                  if (arg.argumentExpression is BooleanLiteral) {
                    final value =
                        (arg.argumentExpression as BooleanLiteral).value;
                    if (argName == 'isNullable') isNullable = value;
                    if (argName == 'isGuarded') isGuarded = value;
                  }
                }
              }

              String? baseType;
              String? castType;
              String? enumTypeName;

              switch (typeName) {
                case 'TextColumn':
                  baseType = 'String';
                  castType = 'string';
                  break;
                case 'IntColumn':
                case 'IntegerColumn':
                  baseType = 'int';
                  castType = 'int';
                  break;
                case 'DoubleColumn':
                  baseType = 'double';
                  castType = 'double';
                  break;
                case 'BoolColumn':
                case 'BooleanColumn':
                  baseType = 'bool';
                  castType = 'bool';
                  break;
                case 'DateTimeColumn':
                case 'CreatedAtColumn':
                case 'UpdatedAtColumn':
                case 'DeletedAtColumn':
                  baseType = 'DateTime';
                  castType = 'datetime';
                  break;
                case 'IdColumn':
                  baseType = 'dynamic';
                  castType = 'id';
                  break;
                case 'JsonColumn':
                  baseType = 'dynamic';
                  castType = 'json';
                  break;
                case 'ArrayColumn':
                  baseType = 'List<dynamic>';
                  castType = 'array';
                  break;
                case 'ObjectColumn':
                  baseType = 'Map<String, dynamic>';
                  castType = 'object';
                  break;
                case 'EnumColumn':
                  if (staticType is InterfaceType &&
                      staticType.typeArguments.isNotEmpty) {
                    final argType = staticType.typeArguments.first
                        .getDisplayString();
                    if (argType != 'Enum' && argType != 'dynamic') {
                      baseType = argType;
                      enumTypeName = argType;
                      castType = 'string';
                    }
                  }
                  break;
              }

              if (dbName != null && baseType != null) {
                final dartType = (isNullable && baseType != 'dynamic')
                    ? '$baseType?'
                    : baseType;

                columnsData.add(
                  ColumnInfo(
                    propertyName: propertyName,
                    dbName: dbName,
                    baseType: baseType,
                    dartType: dartType,
                    castType: castType!,
                    isNullable: isNullable,
                    isGuarded: isGuarded,
                    columnType: typeName ?? 'Column',
                    enumTypeName: enumTypeName,
                  ),
                );
              }
            }
          }
        }
      }
    }
  }
}

class ColumnInfo {
  final String propertyName;
  final String dbName;
  final String baseType;
  final String dartType;
  final String castType;
  final bool isNullable;
  final bool isGuarded;
  final String columnType;
  final String? enumTypeName;

  bool get isEnum => enumTypeName != null;

  ColumnInfo({
    required this.propertyName,
    required this.dbName,
    required this.baseType,
    required this.dartType,
    required this.castType,
    required this.isNullable,
    required this.isGuarded,
    required this.columnType,
    this.enumTypeName,
  });
}
