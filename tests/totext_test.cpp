#include "stride/parser/arraynode.h"
#include "stride/parser/ast.h"
#include "stride/parser/declarationnode.h"
#include "stride/parser/entitynode.h"
#include "stride/parser/expressionnode.h"
#include "stride/parser/functionnode.h"
#include "stride/parser/generatorrangenode.h"
#include "stride/parser/importnode.h"
#include "stride/parser/listnode.h"
#include "stride/parser/memberaccessnode.h"
#include "stride/parser/packagenode.h"
#include "stride/parser/platformnode.h"
#include "stride/parser/propertynode.h"
#include "stride/parser/rangenode.h"
#include "stride/parser/streamnode.h"
#include "stride/parser/valuenode.h"
#include "gtest/gtest.h"

using namespace strd;

TEST(ToTextTest, ValueNodes) {
  ValueNode iv((int64_t)42, "test", 1);
  EXPECT_EQ(iv.toText(0, 2, false), "42");

  ValueNode rv(3.1415, "test", 1);
  // to_string might have different precision but let's check prefix
  EXPECT_TRUE(rv.toText(0, 2, false).find("3.14150") == 0);

  ValueNode sv("hello", "test", 1);
  EXPECT_EQ(sv.toText(0, 2, false), "\"hello\"");

  ValueNode svEsc(std::string("a \"quote\" \\ \n\t\r\x01"), "test", 1);
  EXPECT_EQ(svEsc.toText(0, 2, false), "\"a \\\"quote\\\" \\\\ \\n\\t\\r\\x01\"");

  ValueNode swon(true, "test", 1);
  EXPECT_EQ(swon.toText(0, 2, false), "on ");

  ValueNode swoff(false, "test", 1);
  EXPECT_EQ(swoff.toText(0, 2, false), "off ");
}

TEST(ToTextTest, EntityNode) {
  EntityNode entity("MyEntity", "test", 1);
  EXPECT_EQ(entity.toText(0, 2, false), "MyEntity");
}

TEST(ToTextTest, PropertyNode) {
  auto val = std::make_shared<ValueNode>((int64_t)10, "test", 1);
  PropertyNode prop("age", val, "test", 1);
  EXPECT_EQ(prop.toText(0, 2, false), "age: 10");
  EXPECT_EQ(prop.toText(2, 2, false), "  age: 10");
}

TEST(ToTextTest, DeclarationNode) {
  auto props = std::make_shared<ListNode>("test", 1);
  auto p1 = std::make_shared<PropertyNode>(
      "p1", std::make_shared<ValueNode>((int64_t)1, "test", 1), "test", 1);
  props->addChild(p1);

  DeclarationNode decl("myObj", "MyType", props, "test", 1);
  std::string expected = "MyType myObj {\n  p1: 1\n}";
  EXPECT_EQ(decl.toText(0, 2, false), expected);
}

TEST(ToTextTest, ListNode) {
  auto list = std::make_shared<ListNode>("test", 1);
  list->addChild(std::make_shared<ValueNode>((int64_t)1, "test", 1));
  EXPECT_EQ(list->toText(0, 2, false), "[ 1 ]");

  list->addChild(std::make_shared<ValueNode>((int64_t)2, "test", 1));
  std::string expected = "[ \n1, 2\n ]";
  EXPECT_EQ(list->toText(0, 2, false), expected);
}

TEST(ToTextTest, FunctionNode) {
  auto props = std::make_shared<ListNode>("test", 1);
  auto p1 = std::make_shared<PropertyNode>(
      "param", std::make_shared<ValueNode>((int64_t)5, "test", 1), "test", 1);
  props->addChild(p1);

  FunctionNode func("myFunc", props, "test", 1);
  EXPECT_EQ(func.toText(0, 2, false), "myFunc(param: 5 )");
}

TEST(ToTextTest, StreamNode) {
  auto n1 = std::make_shared<ValueNode>((int64_t)1, "test", 1);
  auto n2 = std::make_shared<ValueNode>((int64_t)2, "test", 1);
  auto n3 = std::make_shared<ValueNode>((int64_t)3, "test", 1);

  auto s2 = std::make_shared<StreamNode>(n2, n3, "test", 1);
  auto s1 = std::make_shared<StreamNode>(n1, s2, "test", 1);

  EXPECT_EQ(s1->toText(0, 2, false), "1 >> 2 >> 3;");
}

TEST(ToTextTest, ArrayNode) {
  auto indexList = std::make_shared<ListNode>("test", 1);
  indexList->addChild(std::make_shared<ValueNode>((int64_t)5, "test", 1));
  ArrayNode array("MyBundle", indexList, "test", 1);
  EXPECT_EQ(array.toText(0, 2, false), "MyBundle[ 5 ]");
}

TEST(ToTextTest, ExpressionNode) {
  auto n1 = std::make_shared<ValueNode>((int64_t)10, "test", 1);
  auto n2 = std::make_shared<ValueNode>((int64_t)5, "test", 1);
  ExpressionNode exp(ExpressionNode::Multiply, n1, n2, "test", 1);
  EXPECT_EQ(exp.toText(0, 2, false), "(10 * 5)");
}

TEST(ToTextTest, ImportNode) {
  ImportNode imp("MyFile", "test", 1, "Alias");
  EXPECT_EQ(imp.toText(0, 2, false), "import MyFile as Alias;");

  ImportNode imp2("OtherFile", "test", 1);
  EXPECT_EQ(imp2.toText(0, 2, false), "import OtherFile;");
}

TEST(ToTextTest, MemberAccessNode) {
  MemberAccessNode pp("MyBlock", "InputPort", "test", 1);
  EXPECT_EQ(pp.toText(0, 2, false), "MyBlock.InputPort");
}

TEST(ToTextTest, RangeNode) {
  auto start = std::make_shared<ValueNode>((int64_t)1, "test", 1);
  auto end = std::make_shared<ValueNode>((int64_t)10, "test", 1);
  RangeNode range(start, end, "test", 1);
  EXPECT_EQ(range.toText(0, 2, false), "1:10");
}

TEST(ToTextTest, SystemNode) {
  SystemNode sys("MyPlatform", 1, 2, "test", 1);
  EXPECT_EQ(sys.toText(0, 2, false), "use MyPlatform 1.2;");
}

TEST(ToTextTest, PackageNode) {
  PackageNode pkg("Filters", "test", 1);
  EXPECT_EQ(pkg.toText(0, 2, false), "package Filters;");
  EXPECT_EQ(pkg.packageName(), "Filters");
  EXPECT_EQ(pkg.fullPackageName(), "Filters");

  PackageNode pkgScoped("Biquad", "test", 1);
  pkgScoped.addScope("Audio");
  pkgScoped.addScope("Filters");
  EXPECT_EQ(pkgScoped.toText(0, 2, false), "package Audio::Filters::Biquad;");
  EXPECT_EQ(pkgScoped.fullPackageName(), "Audio::Filters::Biquad");
  const auto &segs = pkgScoped.packageSegments();
  ASSERT_EQ(segs.size(), 3);
  EXPECT_EQ(segs[0], "Audio");
  EXPECT_EQ(segs[1], "Filters");
  EXPECT_EQ(segs[2], "Biquad");
}

TEST(ToTextTest, GeneratorRangeNode) {
  auto start = std::make_shared<ValueNode>((int64_t)0, "test", 1);
  auto end = std::make_shared<ValueNode>((int64_t)8, "test", 1);
  GeneratorRangeNode gen(start, end, "test", 1);
  EXPECT_EQ(gen.toText(0, 2, false), "0..8");

  auto startStep = std::make_shared<ValueNode>((int64_t)0, "test", 1);
  auto step = std::make_shared<ValueNode>((int64_t)2, "test", 1);
  auto endStep = std::make_shared<ValueNode>((int64_t)8, "test", 1);
  GeneratorRangeNode genStepped(startStep, step, endStep, "test", 1);
  EXPECT_EQ(genStepped.toText(0, 2, false), "0..2..8");

  auto startRev = std::make_shared<ValueNode>((int64_t)8, "test", 1);
  auto stepRev = std::make_shared<ValueNode>((int64_t)-2, "test", 1);
  auto endRev = std::make_shared<ValueNode>((int64_t)0, "test", 1);
  GeneratorRangeNode genRev(startRev, stepRev, endRev, "test", 1);
  EXPECT_EQ(genRev.toText(0, 2, false), "8..-2..0");
}


// Every node gets its own serial number, which is never given again: not to
// a copy, and not to a node made where a freed one was.
TEST(ASTNodeTest, SerialNumbersAreNeverReused) {
  auto first = std::make_shared<ValueNode>((int64_t)1, "test", 1);
  auto second = std::make_shared<ValueNode>((int64_t)1, "test", 1);
  EXPECT_NE(first->serial(), 0u);
  EXPECT_NE(first->serial(), second->serial());

  ValueNode copy(*first);
  EXPECT_NE(copy.serial(), first->serial());
  const auto before = copy.serial();
  copy = *second;
  EXPECT_EQ(copy.serial(), before);

  const auto freed = first->serial();
  first.reset();
  for (int i = 0; i < 100; ++i) {
    auto again = std::make_shared<ValueNode>((int64_t)1, "test", 1);
    EXPECT_GT(again->serial(), freed);
  }
}
